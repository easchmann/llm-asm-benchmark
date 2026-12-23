.section .text
.globl axpy
.type axpy, @function
axpy:
    /* 
     * System V AMD64 ABI calling convention:
     *   rdi = n (long)
     *   xmm0 = a (double)
     *   rsi = x (const double *)
     *   rdx = y (double *)
     * All registers used are caller-saved; no stack frame needed.
     */

    mov     %rdi, %rax            # rax = n
    and     $-4, %rax             # rax = n & -4  (largest multiple of 4 <= n)
    xor     %rcx, %rcx            # rcx = element index i = 0

    vbroadcastsd %xmm0, %ymm0     # ymm0 = [a, a, a, a]  (AVX2)

.Lvector_loop:
    cmp     %rax, %rcx            # while (i < n_vec)
    jae     .Lscalar_loop

    vmovupd (%rsi,%rcx,8), %ymm1      # load x[i..i+3]  (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1       # ymm1 = a * x
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1  # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)      # store y[i..i+3]

    add     $4, %rcx            # i += 4
    jmp     .Lvector_loop

.Lscalar_loop:
    cmp     %rdi, %rcx            # while (i < n)
    jae     .Lend

    vmovsd  (%rsi,%rcx,8), %xmm1      # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1       # xmm1 = a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1  # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)      # store y[i]

    inc     %rcx                # i += 1
    jmp     .Lscalar_loop

.Lend:
    vzeroupper                  # clear upper ymm state before returning
    ret

.size axpy, .-axpy
