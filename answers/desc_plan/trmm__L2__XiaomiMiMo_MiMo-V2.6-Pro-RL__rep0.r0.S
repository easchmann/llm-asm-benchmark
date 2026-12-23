/*
 * trmm:  B := alpha * A^T * B
 *
 *   A : m x m unit lower triangular, row-major (diagonal is implicit 1,
 *       only the strictly lower part A(k,i), k > i, is read).
 *   B : m x n, row-major, overwritten in place.
 *
 *   B_out[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A(k,i) * B[k][j] )
 *
 * Algorithm (in place, i = 0 .. m-1):
 *     for k = i+1 .. m-1 :  row i += A(k,i) * row k        (row k untouched yet)
 *     row i *= alpha                                     (unit diagonal term)
 *
 * Uses AVX (vbroadcastsd, vmovupd, vmulpd, vaddpd) for the row bodies and
 * AVX/SSE2 style scalar ops for the 1..3 element remainders.  All accesses
 * are unaligned.  No calls, no AVX-512.
 *
 * SysV ABI: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
 */

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        subq    $16, %rsp
        vmovsd  %xmm0, (%rsp)              # (%rsp) = alpha (kept for the whole function)
        vbroadcastsd (%rsp), %ymm14        # ymm14 = alpha x 4

        leaq    (,%rdi,8), %r12            # r12 = 8*m = A row stride / A column walk
        leaq    (,%rsi,8), %r13            # r13 = 8*n = B row stride == B row byte length
        movq    %rcx, %r14                 # r14 = &B[i][0]  (i = 0)
        #                               rdx = &A[i][i]  (i = 0), the column base pointer
        xorl    %r10d, %r10d               # i = 0

.Li_loop:                               # for i = 0 .. m-1
        leaq    (%rdx,%r12), %rbx          # rbx = &A[i+1][i] : first element used from column i
        leaq    (%r14,%r13), %r15          # r15 = &B[i+1][0] : first source row
        leaq    1(%r10), %r11              # k = i+1

.Lk_loop:                               # for k = i+1 .. m-1
        cmpq    %rdi, %r11
        jae     .Lk_done

        vbroadcastsd (%rbx), %ymm5         # ymm5 = A(k,i) x 4

        /* ---- row axpy:  B[i][*] += A(k,i) * B[k][*] -------------------- */
        movq    %r13, %r8
        andq    $-32, %r8                  # r8 = 8n & ~31  (bytes covered by the AVX part)
        movq    %r8, %r9
        andq    $-128, %r9                 # bytes processed by the 4-chunk main loop
        movq    %r14, %rax                 # rax = dst pointer into row i
        movq    %r15, %rcx                 # rcx = src pointer into row k
        testq   %r9, %r9
        je      .Lax1
        addq    %r14, %r9                  # r9 = end of the 4-chunk loop
.Lax4:
        vmovupd    (%rax), %ymm0
        vmovupd  32(%rax), %ymm1
        vmovupd  64(%rax), %ymm2
        vmovupd  96(%rax), %ymm3
        vmovupd    (%rcx), %ymm6
        vmovupd  32(%rcx), %ymm7
        vmovupd  64(%rcx), %ymm8
        vmovupd  96(%rcx), %ymm9
        vmulpd  %ymm5, %ymm6, %ymm6
        vmulpd  %ymm5, %ymm7, %ymm7
        vmulpd  %ymm5, %ymm8, %ymm8
        vmulpd  %ymm5, %ymm9, %ymm9
        vaddpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm7, %ymm1, %ymm1
        vaddpd  %ymm8, %ymm2, %ymm2
        vaddpd  %ymm9, %ymm3, %ymm3
        vmovupd %ymm0,    (%rax)
        vmovupd %ymm1,  32(%rax)
        vmovupd %ymm2,  64(%rax)
        vmovupd %ymm3,  96(%rax)
        addq    $128, %rax
        addq    $128, %rcx
        cmpq    %r9, %rax
        jb      .Lax4
.Lax1:
        leaq    (%r14,%r8), %r9            # r9 = end of the AVX part (0..3 chunks left)
.Lax1_loop:
        cmpq    %r9, %rax
        jae     .Lax_tail
        vmovupd (%rax), %ymm0
        vmovupd (%rcx), %ymm1
        vmulpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        addq    $32, %rcx
        jmp     .Lax1_loop
.Lax_tail:
        leaq    (%r14,%r13), %r9           # r9 = end of the whole row
.Lax_tail_loop:
        cmpq    %r9, %rax
        jae     .Lax_done
        vmovsd  (%rax), %xmm0
        vmovsd  (%rcx), %xmm1
        vmulsd  %xmm5, %xmm1, %xmm1        # low lane of ymm5 = A(k,i)
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        addq    $8, %rcx
        jmp     .Lax_tail_loop
.Lax_done:
        /* ---------------------------------------------------------------- */

        addq    %r12, %rbx                 # next A(k,i) : k+1
        addq    %r13, %r15                 # next source row : k+1
        addq    $1, %r11
        jmp     .Lk_loop

.Lk_done:
        /* ---- scale row i:  B[i][*] = alpha * B[i][*] ------------------- */
        movq    %r13, %r8
        andq    $-32, %r8                  # bytes covered by the AVX part
        movq    %r8, %r9
        andq    $-128, %r9                 # bytes processed by the 4-chunk main loop
        movq    %r14, %rax
        testq   %r9, %r9
        je      .Lsc1
        addq    %r14, %r9
.Lsc4:
        vmovupd    (%rax), %ymm0
        vmovupd  32(%rax), %ymm1
        vmovupd  64(%rax), %ymm2
        vmovupd  96(%rax), %ymm3
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm14, %ymm1, %ymm1
        vmulpd  %ymm14, %ymm2, %ymm2
        vmulpd  %ymm14, %ymm3, %ymm3
        vmovupd %ymm0,    (%rax)
        vmovupd %ymm1,  32(%rax)
        vmovupd %ymm2,  64(%rax)
        vmovupd %ymm3,  96(%rax)
        addq    $128, %rax
        cmpq    %r9, %rax
        jb      .Lsc4
.Lsc1:
        leaq    (%r14,%r8), %r9
.Lsc1_loop:
        cmpq    %r9, %rax
        jae     .Lsc_tail
        vmovupd (%rax), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        jmp     .Lsc1_loop
.Lsc_tail:
        leaq    (%r14,%r13), %r9
.Lsc_tail_loop:
        cmpq    %r9, %rax
        jae     .Lsc_done
        vmovsd  (%rax), %xmm0
        vmulsd  (%rsp), %xmm0, %xmm0       # alpha from the stack slot
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        jmp     .Lsc_tail_loop
.Lsc_done:
        /* ---------------------------------------------------------------- */

        addq    $1, %r10                   # i+1
        addq    %r13, %r14                 # next destination row  &B[i+1][0]
        addq    %r12, %rdx                 # next column base &A[i+1][i+1]
        addq    $8, %rdx
        cmpq    %rdi, %r10
        jb      .Li_loop

        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm
