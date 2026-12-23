/* mm3: G = (A*B) * (C*D)
 *
 * Registers on entry (System V):
 *   ni = %rdi, nj = %rsi, nk = %rdx, nl = %rcx, nm = %r8, E = %r9
 *   A, B, F, C, D, G on the stack at 8, 16, 24, 32, 40, 48(%rsp)
 *
 * After the six register pushes (48 bytes):
 *   A = 56(%rsp)  B = 64(%rsp)  F = 72(%rsp)
 *   C = 80(%rsp)  D = 88(%rsp)  G = 96(%rsp)
 *
 * The sizes and E stay in %rdi, %rsi, %rdx, %rcx, %r8, %r9 for the whole
 * function; each kernel only reads them and uses %rax, %rbx, %rbp,
 * %r10, %r12, %r13, %r14, %r15 as working registers.
 *
 * Generic kernel (X = Y*Z:  X is p x q, Y is p x r, Z is r x q):
 *   P = register holding p, R = register holding r, Q = register holding q
 *   %r13 = row pointer into X      (advances 8*q per row)
 *   %r14 = row pointer into Y      (advances 8*r per row)
 *   %r12 = base of Z               (constant)
 *   %r15 = row pointer into Z      (= %r12 at k = 0, advances 8*q per k)
 *   %rbx = i, %rbp = k, %rax = j, %r10 = q & -4
 *   %ymm0 = broadcast Y[i][k], %ymm1/%ymm2 temporaries.
 *
 * Each of the three products is spelled out so that the sizes can be read
 * directly from the argument registers without spilling anything.
 */

        .text
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---------- 1) E = A * B : p = ni, r = nk, q = nj ---------- */
        movq    %r9, %r13               /* X = E            */
        movq    56(%rsp), %r14          /* Y = A            */
        movq    64(%rsp), %r12          /* Z = B            */

        movq    %rsi, %r10              /* r10 = q & -4     */
        andq    $-4, %r10
        xorq    %rbx, %rbx              /* i = 0            */
1:      cmpq    %rdi, %rbx              /* i < p ?          */
        jae     10f
        vxorpd  %ymm3, %ymm3, %ymm3     /* zero row i of X  */
        xorq    %rax, %rax
2:      cmpq    %r10, %rax
        jae     3f
        vmovupd %ymm3, (%r13,%rax,8)
        addq    $4, %rax
        jmp     2b
3:      cmpq    %rsi, %rax
        jae     4f
        movq    $0, (%r13,%rax,8)
        addq    $1, %rax
        jmp     3b
4:      movq    %r12, %r15              /* k = 0, Z row 0   */
        xorq    %rbp, %rbp
5:      cmpq    %rdx, %rbp              /* k < r ?          */
        jae     9f
        vbroadcastsd (%r14,%rbp,8), %ymm0      /* y = Y[i][k] */
        xorq    %rax, %rax
6:      cmpq    %r10, %rax
        jae     7f
        vmovupd (%r15,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  (%r13,%rax,8), %ymm2, %ymm1
        vmovupd %ymm1, (%r13,%rax,8)
        addq    $4, %rax
        jmp     6b
7:      cmpq    %rsi, %rax
        jae     8f
        vmovsd  (%r15,%rax,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  (%r13,%rax,8), %xmm2, %xmm1
        vmovsd  %xmm1, (%r13,%rax,8)
        addq    $1, %rax
        jmp     7b
8:      leaq    (%r15,%rsi,8), %r15     /* next row of Z    */
        addq    $1, %rbp                /* k++              */
        jmp     5b
9:      leaq    (%r13,%rsi,8), %r13     /* next row of X    */
        leaq    (%r14,%rdx,8), %r14     /* next row of Y    */
        addq    $1, %rbx                /* i++              */
        jmp     1b
10:

        /* ---------- 2) F = C * D : p = nj, r = nm, q = nl ---------- */
        movq    72(%rsp), %r13          /* X = F            */
        movq    80(%rsp), %r14          /* Y = C            */
        movq    88(%rsp), %r12          /* Z = D            */

        movq    %rcx, %r10              /* r10 = q & -4     */
        andq    $-4, %r10
        xorq    %rbx, %rbx
1:      cmpq    %rsi, %rbx              /* i < p ?          */
        jae     10f
        vxorpd  %ymm3, %ymm3, %ymm3
        xorq    %rax, %rax
2:      cmpq    %r10, %rax
        jae     3f
        vmovupd %ymm3, (%r13,%rax,8)
        addq    $4, %rax
        jmp     2b
3:      cmpq    %rcx, %rax
        jae     4f
        movq    $0, (%r13,%rax,8)
        addq    $1, %rax
        jmp     3b
4:      movq    %r12, %r15
        xorq    %rbp, %rbp
5:      cmpq    %r8, %rbp               /* k < r ?          */
        jae     9f
        vbroadcastsd (%r14,%rbp,8), %ymm0
        xorq    %rax, %rax
6:      cmpq    %r10, %rax
        jae     7f
        vmovupd (%r15,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  (%r13,%rax,8), %ymm2, %ymm1
        vmovupd %ymm1, (%r13,%rax,8)
        addq    $4, %rax
        jmp     6b
7:      cmpq    %rcx, %rax
        jae     8f
        vmovsd  (%r15,%rax,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  (%r13,%rax,8), %xmm2, %xmm1
        vmovsd  %xmm1, (%r13,%rax,8)
        addq    $1, %rax
        jmp     7b
8:      leaq    (%r15,%rcx,8), %r15
        addq    $1, %rbp
        jmp     5b
9:      leaq    (%r13,%rcx,8), %r13
        leaq    (%r14,%r8,8), %r14
        addq    $1, %rbx
        jmp     1b
10:

        /* ---------- 3) G = E * F : p = ni, r = nj, q = nl ---------- */
        movq    96(%rsp), %r13          /* X = G            */
        movq    %r9, %r14               /* Y = E            */
        movq    72(%rsp), %r12          /* Z = F            */

        movq    %rcx, %r10              /* r10 = q & -4     */
        andq    $-4, %r10
        xorq    %rbx, %rbx
1:      cmpq    %rdi, %rbx              /* i < p ?          */
        jae     10f
        vxorpd  %ymm3, %ymm3, %ymm3
        xorq    %rax, %rax
2:      cmpq    %r10, %rax
        jae     3f
        vmovupd %ymm3, (%r13,%rax,8)
        addq    $4, %rax
        jmp     2b
3:      cmpq    %rcx, %rax
        jae     4f
        movq    $0, (%r13,%rax,8)
        addq    $1, %rax
        jmp     3b
4:      movq    %r12, %r15
        xorq    %rbp, %rbp
5:      cmpq    %rsi, %rbp              /* k < r ?          */
        jae     9f
        vbroadcastsd (%r14,%rbp,8), %ymm0
        xorq    %rax, %rax
6:      cmpq    %r10, %rax
        jae     7f
        vmovupd (%r15,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  (%r13,%rax,8), %ymm2, %ymm1
        vmovupd %ymm1, (%r13,%rax,8)
        addq    $4, %rax
        jmp     6b
7:      cmpq    %rcx, %rax
        jae     8f
        vmovsd  (%r15,%rax,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  (%r13,%rax,8), %xmm2, %xmm1
        vmovsd  %xmm1, (%r13,%rax,8)
        addq    $1, %rax
        jmp     7b
8:      leaq    (%r15,%rcx,8), %r15
        addq    $1, %rbp
        jmp     5b
9:      leaq    (%r13,%rcx,8), %r13
        leaq    (%r14,%rsi,8), %r14
        addq    $1, %rbx
        jmp     1b
10:

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
