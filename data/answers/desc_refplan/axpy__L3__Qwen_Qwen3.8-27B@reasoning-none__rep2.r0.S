# axpy: y[i] = y[i] + a * x[i], for i = 0..n-1
#
# System V calling convention:
#   rdi = n (long)
#   rsi = x (const double *)
#   rdx = y (double *)
#   xmm0 = a (double)

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Save nothing; all registers used are caller-saved.
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    #
    # We'll use:
    #   rax = n rounded down to multiple of 4 (end of vector part)
    #   rcx = loop index i
    #   rsi = x pointer (keep)
    #   rdx = y pointer (keep)
    #   ymm0 = broadcast of a
    #
    # Plan:
    # 1. Compute rax = n & -4 (multiple of 4 <= n)
    # 2. Broadcast a into ymm0
    # 3. Vector loop: process 4 doubles at a time while i < rax
    # 4. Scalar loop: process remaining doubles while i < n (original)
    # 5. vzeroupper, ret

    # Save original n before we modify rdi
    mov rax, rdi              # rax = n
    and rax, -4               # rax = n & -4, end of vector portion
    # rdi still holds original n for the scalar loop condition

    # Broadcast a (in xmm0) to all four lanes of ymm0
    vbroadcastsd ymm0, [xmm0]

    # Set up loop indices
    xor ecx, ecx              # i = 0
    # rsi = x, rdx = y already set

    # Vector loop: process 4 doubles at a time
    # i is in ecx, we iterate while i < rax
    # Each iteration: i advances by 4
    .Lvector_loop:
    cmp rcx, rax
    jae .Lend_vector          # if i >= rax, skip to scalar part

    # Load x[i..i+3] and y[i..i+3]
    # Address for x: rsi + 8*rcx
    # Address for y: rdx + 8*rcx
    vmovupd ymm1, 0(%rsi, %rcx, 8)    # ymm1 = x[i..i+3]
    vmulpd  ymm1, ymm0, ymm1          # ymm1 = a * x[i..i+3]
    vaddpd  ymm1, ymm1, 0(%rdx, %rcx, 8)  # ymm1 = a*x + y[i..i+3]
    vmovupd 0(%rdx, %rcx, 8), ymm1    # y[i..i+3] = ymm1

    add rcx, 4                # i += 4
    jmp .Lvector_loop

.Lend_vector:
    # Now rcx = rax (multiple of 4), process remaining n - rax elements scalarly
    # Scalar loop: while rcx < rdi (original n)
.Lscalar_loop:
    cmp rcx, rdi
    jae .Lend_scalar          # if i >= n, done

    # y[i] = y[i] + a * x[i]
    vmulsd  xmm0, 0(%rsi, %rcx, 8)  # xmm0 = a * x[i]  (but wait, xmm0 holds a; we need to be careful)
    # Actually, let's use ymm1 or a temporary. We'll use ymm1 as a temp.
    vmulsd  ymm1, 0(%rsi, %rcx, 8)  # ymm1 low = a * x[i], but ymm1 has other lanes from before
    # Hmm, better to use scalar loads/mults/adds
    vmulsd  xmm1, xmm0, 0(%rsi, %rcx, 8)  # xmm1 = a * x[i]
    vaddsd  xmm1, xmm1, 0(%rdx, %rcx, 8)  # xmm1 = a*x[i] + y[i]
    vmovsd  0(%rdx, %rcx, 8), xmm1        # y[i] = xmm1

    inc rcx                 # i += 1
    jmp .Lscalar_loop

.Lend_scalar:
    vzeroupper
    ret

    .size axpy, .-axpy
