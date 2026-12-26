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
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    #
    # We'll use:
    #   rax = n rounded down to multiple of 4 (end of vector part)
    #   rcx = loop index i
    #   rsi = x pointer (keep)
    #   rdx = y pointer (keep)
    #   ymm0 = broadcast of a

    # Save original n in rdi, compute rax = n & ~3
    movq  rax, rdi
    andq  rax, -4
    # rdi still holds original n

    # Broadcast a from xmm0 to ymm0
    vbroadcastsd ymm0, xmm0

    # Vector loop: process 4 doubles at a time
    # Use rsi and rdx as pointers, advance by 32 bytes each iteration
    # Count: rax / 4 iterations
    movq  rcx, rax
    shrq  rcx, 2          # number of vector iterations

    # Use rdi for the scalar loop count (remaining elements)
    subq  rdi, rax        # rdi = n - rax = remainder

.Lvector_loop:
    testq rcx, rcx
    jz    .Lscalar_start

    # Load x[i..i+3] and y[i..i+3]
    vmovupd ymm1, 0(%rsi)
    vmulpd  ymm1, ymm0, ymm1
    vaddpd  ymm1, ymm1, 0(%rdx)
    vmovupd 0(%rdx), ymm1

    addq  $32, %rsi
    addq  $32, %rdx
    decq  rcx
    jmp   .Lvector_loop

.Lscalar_start:
    # Scalar loop for remaining rdi elements
.Lscalar_loop:
    testq rdi, rdi
    jz    .Lend

    # y[i] = y[i] + a * x[i]
    # Use xmm1 as temp
    vmulsd  xmm1, xmm0, 0(%rsi)
    vaddsd  xmm1, xmm1, 0(%rdx)
    vmovsd  0(%rdx), xmm1

    addq  $8, %rsi
    addq  $8, %rdx
    decq  rdi
    jmp   .Lscalar_loop

.Lend:
    vzeroupper
    ret

    .size axpy, .-axpy
