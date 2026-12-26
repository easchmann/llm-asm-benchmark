.section .text
.globl scal
.type scal, @function
scal:
    # System V AMD64 ABI: rdi = n, rsi = x, xmm0 = a
    # Compute end index for vector loop (largest multiple of 4 <= n)
    movq    %rdi, %rax            # rax = n
    andq    $-4, %rax             # rax = n & -4

    # Broadcast scalar a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Element index i = 0
    xorq    %rcx, %rcx

.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lscalar_loop         # if i >= n_vec_end, exit vector loop

    # Load 4 doubles, multiply by a, store back
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi, %rcx, 8)

    addq    $4, %rcx              # i += 4
    jmp     .Lvector_loop

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Lend                 # if i >= n, done

    # Scalar multiply for remaining 1-3 elements
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1   # low lane of ymm0 == a
    vmovsd  %xmm1, (%rsi, %rcx, 8)

    incq    %rcx
    jmp     .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size scal, .-scal
