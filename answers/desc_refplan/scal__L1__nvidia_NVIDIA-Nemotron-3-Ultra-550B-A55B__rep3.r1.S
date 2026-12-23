.section .text
.globl scal
.type scal, @function
scal:
    # System V AMD64 ABI: rdi = n, rsi = x, xmm0 = a
    # rcx = element index i
    # rax = n rounded down to multiple of 4
    # ymm0 = broadcast(a) for vector part; xmm0 keeps a for scalar part
    # ymm1 = temporary vector register

    xorq    %rcx, %rcx              # i = 0
    movq    %rdi, %rax              # rax = n
    andq    $-4, %rax               # rax = n & -4  (largest multiple of 4 ≤ n)

    vbroadcastsd %xmm0, %ymm0       # broadcast a to all four lanes of ymm0

.Lvector_loop:
    cmpq    %rcx, %rax
    jge     .Lscalar_loop           # exit vector loop when i ≥ n&~3

    vmovupd (%rsi, %rcx, 8), %ymm1  # load 4 doubles from x[i]
    vmulpd  %ymm0, %ymm1, %ymm1      # ymm1 = ymm1 * a
    vmovupd %ymm1, (%rsi, %rcx, 8)  # store back to x[i]

    addq    $4, %rcx                # i += 4
    jmp     .Lvector_loop

.Lscalar_loop:
    cmpq    %rcx, %rdi
    jge     .Lend                   # exit when i ≥ n

    vmovsd  (%rsi, %rcx, 8), %xmm1  # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1      # xmm1 = xmm1 * a  (low lane of xmm0)
    vmovsd  %xmm1, (%rsi, %rcx, 8)  # store back

    incq    %rcx                    # i += 1
    jmp     .Lscalar_loop

.Lend:
    vzeroupper                      # clear upper halves of ymm registers
    ret

.size scal, .-scal
