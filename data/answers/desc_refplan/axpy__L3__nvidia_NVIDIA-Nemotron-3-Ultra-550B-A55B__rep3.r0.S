# void axpy(long n, double a, const double *x, double *y)
# Computes y[i] += a * x[i] for i = 0 .. n-1.
# System V AMD64 ABI: n in rdi, a in xmm0, x in rsi, y in rdx.
# Uses AVX2 (256-bit) for the vector part, VEX-encoded scalar for the remainder.

.section .text
.p2align 4
.globl axpy
.type   axpy, @function

axpy:
    # ------------------------------------------------------------
    # Register assignment
    #   rdi = n (preserved for scalar loop bound)
    #   rsi = x (read only)
    #   rdx = y (read/write)
    #   xmm0 = a (scalar, also low lane of ymm0)
    #   rax = n_vec = n & -4  (end index of vector loop)
    #   rcx = element index i
    #   ymm0 = broadcast(a)   (four lanes)
    #   ymm1 = temporary vector
    #   xmm1 = temporary scalar
    # ------------------------------------------------------------

    mov     %rdi, %rax          # copy n
    and     $-4, %rax           # round down to multiple of 4 (n_vec)
    xor     %rcx, %rcx          # i = 0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = {a,a,a,a}  (AVX2)

    # ---------- Vector loop: 4 doubles per iteration ----------
    .p2align 4
.Lvec_loop:
    cmp     %rax, %rcx
    jge     .Lscalar_loop       # exit if i >= n_vec

    vmovupd (%rsi,%rcx,8), %ymm1        # load  x[i..i+3]  (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1         # ymm1 = a * x
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1 # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)        # store y[i..i+3]

    add     $4, %rcx
    jmp     .Lvec_loop

    # ---------- Scalar loop: remaining 0..3 elements ----------
    .p2align 4
.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Ldone            # exit if i >= n

    vmovsd  (%rsi,%rcx,8), %xmm1        # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1         # xmm1 = a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1 # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)        # store y[i]

    inc     %rcx
    jmp     .Lscalar_loop

    # ---------- Epilogue ----------
.Ldone:
    vzeroupper              # avoid SSE/AVX transition penalty
    ret

.size axpy, .-axpy
