/* mm3.S - Matrix triple product: G = (A*B) * (C*D) using E,F as scratch
 * System V AMD64 ABI, AT&T syntax, AVX2.
 */
#include <linux/unistd.h>

.section .text
.global mm3
.type mm3, @function
mm3:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Product 1: E = A * B
     *   p = ni (rdi), r = nk (rdx), q = nj (rsi)
     *   Y = A (56(%rsp)), Z = B (64(%rsp)), X = E (r9)
     * ------------------------------------------------------------ */
    movq    56(%rsp), %r12          /* Z base = B */
    movq    %r9, %r13               /* X base = E */
    movq    64(%rsp), %r14          /* Y base = A */
    movq    %rsi, %r10              /* q = nj */
    andq    $-4, %r10               /* r10 = q & -4 */
    xorq    %rbx, %rbx              /* i = 0 */

.L_i_loop1:
    /* Zero row i of X (E) */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax              /* j = 0 */
.L_zero_vec1:
    cmpq    %r10, %rax
    jge     .L_zero_sca1
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L_zero_vec1
.L_zero_sca1:
    cmpq    %rsi, %rax
    jge     .L_k_loop1
    vmovq   %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .L_zero_sca1

.L_k_loop1:
    xorq    %rbp, %rbp              /* k = 0 */
    movq    %r12, %r15              /* r15 = Z base (B) */
.L_k_iter1:
    cmpq    %rdx, %rbp              /* nk */
    jge     .L_next_i1
    /* Broadcast Y[i][k] = A[i*nk + k] */
    vmovsd  (%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Vector part over j */
    xorq    %rax, %rax
.L_vec1:
    cmpq    %r10, %rax
    jge     .L_sca1
    vmovupd (%r15,%rax,8), %ymm1    /* Z[k][j] */
    vmovupd (%r13,%rax,8), %ymm2    /* X[i][j] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L_vec1

.L_sca1:
    cmpq    %rsi, %rax
    jge     .L_next_k1
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .L_sca1

.L_next_k1:
    incq    %rbp
    addq    %rsi, %rsi              /* rsi = nj, stride of Z row = nj*8 */
    leaq    (%r15,%rsi,8), %r15     /* r15 += nj*8 */
    subq    %rsi, %rsi              /* restore rsi = nj */
    jmp     .L_k_iter1

.L_next_i1:
    addq    %rsi, %rsi
    leaq    (%r13,%rsi,8), %r13     /* r13 += nj*8 */
    subq    %rsi, %rsi
    addq    %rdx, %rdx
    leaq    (%r14,%rdx,8), %r14     /* r14 += nk*8 */
    subq    %rdx, %rdx
    incq    %rbx
    cmpq    %rdi, %rbx              /* ni */
    jl      .L_i_loop1

    /* ------------------------------------------------------------
     * Product 2: F = C * D
     *   p = nj (rsi), r = nm (r8), q = nl (rcx)
     *   Y = C (80(%rsp)), Z = D (88(%rsp)), X = F (72(%rsp))
     * ------------------------------------------------------------ */
    movq    88(%rsp), %r12          /* Z base = D */
    movq    72(%rsp), %r13          /* X base = F */
    movq    80(%rsp), %r14          /* Y base = C */
    movq    %rcx, %r10              /* q = nl */
    andq    $-4, %r10               /* r10 = q & -4 */
    xorq    %rbx, %rbx              /* i = 0 */

.L_i_loop2:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.L_zero_vec2:
    cmpq    %r10, %rax
    jge     .L_zero_sca2
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L_zero_vec2
.L_zero_sca2:
    cmpq    %rcx, %rax
    jge     .L_k_loop2
    vmovq   %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .L_zero_sca2

.L_k_loop2:
    xorq    %rbp, %rbp
    movq    %r12, %r15
.L_k_iter2:
    cmpq    %r8, %rbp               /* nm */
    jge     .L_next_i2
    vmovsd  (%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq    %rax, %rax
.L_vec2:
    cmpq    %r10, %rax
    jge     .L_sca2
    vmovupd (%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L_vec2

.L_sca2:
    cmpq    %rcx, %rax
    jge     .L_next_k2
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .L_sca2

.L_next_k2:
    incq    %rbp
    addq    %rcx, %rcx
    leaq    (%r15,%rcx,8), %r15     /* r15 += nl*8 */
    subq    %rcx, %rcx
    jmp     .L_k_iter2

.L_next_i2:
    addq    %rcx, %rcx
    leaq    (%r13,%rcx,8), %r13     /* r13 += nl*8 */
    subq    %rcx, %rcx
    addq    %r8, %r8
    leaq    (%r14,%r8,8), %r14      /* r14 += nm*8 */
    subq    %r8, %r8
    incq    %rbx
    cmpq    %rsi, %rbx              /* nj */
    jl      .L_i_loop2

    /* ------------------------------------------------------------
     * Product 3: G = E * F
     *   p = ni (rdi), r = nj (rsi), q = nl (rcx)
     *   Y = E (r9), Z = F (72(%rsp)), X = G (96(%rsp))
     * ------------------------------------------------------------ */
    movq    72(%rsp), %r12          /* Z base = F */
    movq    96(%rsp), %r13          /* X base = G */
    movq    %r9, %r14               /* Y base = E */
    movq    %rcx, %r10              /* q = nl */
    andq    $-4, %r10
    xorq    %rbx, %rbx              /* i = 0 */

.L_i_loop3:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.L_zero_vec3:
    cmpq    %r10, %rax
    jge     .L_zero_sca3
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L_zero_vec3
.L_zero_sca3:
    cmpq    %rcx, %rax
    jge     .L_k_loop3
    vmovq   %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .L_zero_sca3

.L_k_loop3:
    xorq    %rbp, %rbp
    movq    %r12, %r15
.L_k_iter3:
    cmpq    %rsi, %rbp              /* nj */
    jge     .L_next_i3
    vmovsd  (%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq    %rax, %rax
.L_vec3:
    cmpq    %r10, %rax
    jge     .L_sca3
    vmovupd (%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L_vec3

.L_sca3:
    cmpq    %rcx, %rax
    jge     .L_next_k3
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .L_sca3

.L_next_k3:
    incq    %rbp
    addq    %rcx, %rcx
    leaq    (%r15,%rcx,8), %r15     /* r15 += nl*8 */
    subq    %rcx, %rcx
    jmp     .L_k_iter3

.L_next_i3:
    addq    %rcx, %rcx
    leaq    (%r13,%rcx,8), %r13     /* r13 += nl*8 */
    subq    %rcx, %rcx
    addq    %rsi, %rsi
    leaq    (%r14,%rsi,8), %r14     /* r14 += nj*8 */
    subq    %rsi, %rsi
    incq    %rbx
    cmpq    %rdi, %rbx              /* ni */
    jl      .L_i_loop3

    /* Restore callee-saved registers and return */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
