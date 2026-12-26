/* mm3.S -- three chained matrix multiplies, AVX2 */
/*  G = (A * B) * (C * D)   with scratch E = A*B, F = C*D */
/*  All matrices row-major, double precision. */

.section .text
.align 16
.globl mm3
.type mm3,@function
mm3:
        /* ---------- prologue ---------- */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* after 6 pushes (48 bytes) the stack arguments are at: */
        /* 56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F, */
        /* 80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G */

        /* sizes stay in registers: */
        /* rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E */

        /* ---------- 1) E = A * B  (ni x nk) * (nk x nj) ---------- */
        /* p = ni (rdi), r = nk (rdx), q = nj (rsi) */
        movq    %rdi, %rbx            /* rbx = i = 0 */
        movq    %rsi, %r10
        andq    $-4, %r10             /* r10 = q & -4 = nj & -4 */
        movq    56(%rsp), %r14        /* r14 = A base (Y base) */
        movq    64(%rsp), %r12        /* r12 = B base (Z base) */
        movq    %r9, %r13             /* r13 = E base (X base) */
        vxorpd  %ymm3, %ymm3, %ymm3   /* ymm3 = 0.0 */

mul1_i_loop:
        /* zero row i of E (r13 points to row i of E) */
        movq    %r13, %r11            /* r11 = dest pointer */
        xorl    %eax, %eax
        testq   %r10, %r10
        jz      mul1_scalar_zero
mul1_vector_zero:
        vmovupd %ymm3, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      mul1_vector_zero
mul1_scalar_zero:
        cmpq    %rsi, %rax
        jae     mul1_k_setup
        vmovsd  %xmm3, (%r11,%rax,8)
        incq    %rax
        jmp     mul1_scalar_zero

mul1_k_setup:
        movq    %rdx, %rbp            /* rbp = k = 0 */
        movq    %r12, %r15            /* r15 = row k of B (starts at B) */

mul1_k_loop:
        cmpq    %rbp, %rdx
        je      mul1_next_i

        /* broadcast A[i*nk + k] = *(r14 + k*8) */
        vbroadcastsd (%r14,%rbp,8), %ymm0

        /* vector loop over j */
        xorl    %eax, %eax
        testq   %r10, %r10
        jz      mul1_scalar_loop
mul1_vector_loop:
        vmovupd (%r15,%rax,8), %ymm1          /* load B[k][j:j+4] */
        vmovupd (%r13,%rax,8), %ymm2          /* load E[i][j:j+4] */
        vmulpd  %ymm0, %ymm1, %ymm1           /* ymm1 = ymm0 * ymm1 */
        vaddpd  %ymm1, %ymm2, %ymm2           /* ymm2 = ymm1 + ymm2 */
        vmovupd %ymm2, (%r13,%rax,8)          /* store E[i][j:j+4] */
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      mul1_vector_loop

mul1_scalar_loop:
        cmpq    %rsi, %rax
        jae     mul1_next_k
        vmovsd  (%r15,%rax,8), %xmm1
        vmovsd  (%r13,%rax,8), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rax,8)
        incq    %rax
        jmp     mul1_scalar_loop

mul1_next_k:
        incq    %rbp
        leaq    (%r15,%rsi,8), %r15           /* r15 += nj*8 (next row of B) */
        jmp     mul1_k_loop

mul1_next_i:
        incq    %rbx
        cmpq    %rdi, %rbx
        jge     mul1_done
        leaq    (%r13,%rsi,8), %r13           /* r13 += nj*8 (next row of E) */
        leaq    (%r14,%rdx,8), %r14           /* r14 += nk*8 (next row of A) */
        jmp     mul1_i_loop

mul1_done:

        /* ---------- 2) F = C * D  (nj x nm) * (nm x nl) ---------- */
        /* p = nj (rsi), r = nm (r8), q = nl (rcx) */
        movq    %rsi, %rbx            /* rbx = i = 0 */
        movq    %rcx, %r10
        andq    $-4, %r10             /* r10 = nl & -4 */
        movq    80(%rsp), %r14        /* r14 = C base (Y base) */
        movq    88(%rsp), %r12        /* r12 = D base (Z base) */
        movq    72(%rsp), %r13        /* r13 = F base (X base) */
        vxorpd  %ymm3, %ymm3, %ymm3

mul2_i_loop:
        movq    %r13, %r11
        xorl    %eax, %eax
        testq   %r10, %r10
        jz      mul2_scalar_zero
mul2_vector_zero:
        vmovupd %ymm3, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      mul2_vector_zero
mul2_scalar_zero:
        cmpq    %rcx, %rax
        jae     mul2_k_setup
        vmovsd  %xmm3, (%r11,%rax,8)
        incq    %rax
        jmp     mul2_scalar_zero

mul2_k_setup:
        movq    %r8, %rbp             /* rbp = k = 0 */
        movq    %r12, %r15            /* r15 = row k of D */

mul2_k_loop:
        cmpq    %rbp, %r8
        je      mul2_next_i

        vbroadcastsd (%r14,%rbp,8), %ymm0

        xorl    %eax, %eax
        testq   %r10, %r10
        jz      mul2_scalar_loop
mul2_vector_loop:
        vmovupd (%r15,%rax,8), %ymm1
        vmovupd (%r13,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      mul2_vector_loop

mul2_scalar_loop:
        cmpq    %rcx, %rax
        jae     mul2_next_k
        vmovsd  (%r15,%rax,8), %xmm1
        vmovsd  (%r13,%rax,8), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rax,8)
        incq    %rax
        jmp     mul2_scalar_loop

mul2_next_k:
        incq    %rbp
        leaq    (%r15,%rcx,8), %r15           /* r15 += nl*8 */
        jmp     mul2_k_loop

mul2_next_i:
        incq    %rbx
        cmpq    %rsi, %rbx
        jge     mul2_done
        leaq    (%r13,%rcx,8), %r13           /* r13 += nl*8 */
        leaq    (%r14,%r8,8), %r14            /* r14 += nm*8 */
        jmp     mul2_i_loop

mul2_done:

        /* ---------- 3) G = E * F  (ni x nj) * (nj x nl) ---------- */
        /* p = ni (rdi), r = nj (rsi), q = nl (rcx) */
        movq    %rdi, %rbx            /* rbx = i = 0 */
        movq    %rcx, %r10
        andq    $-4, %r10             /* r10 = nl & -4 */
        movq    %r9, %r14             /* r14 = E base (Y base) */
        movq    72(%rsp), %r12        /* r12 = F base (Z base) */
        movq    96(%rsp), %r13        /* r13 = G base (X base) */
        vxorpd  %ymm3, %ymm3, %ymm3

mul3_i_loop:
        movq    %r13, %r11
        xorl    %eax, %eax
        testq   %r10, %r10
        jz      mul3_scalar_zero
mul3_vector_zero:
        vmovupd %ymm3, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      mul3_vector_zero
mul3_scalar_zero:
        cmpq    %rcx, %rax
        jae     mul3_k_setup
        vmovsd  %xmm3, (%r11,%rax,8)
        incq    %rax
        jmp     mul3_scalar_zero

mul3_k_setup:
        movq    %rsi, %rbp            /* rbp = k = 0 */
        movq    %r12, %r15            /* r15 = row k of F */

mul3_k_loop:
        cmpq    %rbp, %rsi
        je      mul3_next_i

        vbroadcastsd (%r14,%rbp,8), %ymm0

        xorl    %eax, %eax
        testq   %r10, %r10
        jz      mul3_scalar_loop
mul3_vector_loop:
        vmovupd (%r15,%rax,8), %ymm1
        vmovupd (%r13,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      mul3_vector_loop

mul3_scalar_loop:
        cmpq    %rcx, %rax
        jae     mul3_next_k
        vmovsd  (%r15,%rax,8), %xmm1
        vmovsd  (%r13,%rax,8), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rax,8)
        incq    %rax
        jmp     mul3_scalar_loop

mul3_next_k:
        incq    %rbp
        leaq    (%r15,%rcx,8), %r15           /* r15 += nl*8 */
        jmp     mul3_k_loop

mul3_next_i:
        incq    %rbx
        cmpq    %rdi, %rbx
        jge     mul3_done
        leaq    (%r13,%rcx,8), %r13           /* r13 += nl*8 */
        leaq    (%r14,%rsi,8), %r14           /* r14 += nj*8 */
        jmp     mul3_i_loop

mul3_done:

        /* ---------- epilogue ---------- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

.size mm3, .-mm3
