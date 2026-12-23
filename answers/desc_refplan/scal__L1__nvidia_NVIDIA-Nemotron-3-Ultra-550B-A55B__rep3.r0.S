.section .text
.globl scal
.type scal, @function
scal:
    # System V AMD64 ABI: rdi = n, rsi = x, xmm0 = a
    # rcx = element index i
    # rax = n rounded down to multiple of 4
    # ymm0 = broadcast(a) for vector part; xmm0 keeps a for scalar part
    # ymm1 = temporary vector register

    xor     rcx, rcx              # i = 0
    mov     rax, rdi              # rax = n
    and     rax, $-4              # rax = n & -4  (largest multiple of 4 ≤ n)

    vbroadcastsd ymm0, xmm0       # broadcast a to all four lanes of ymm0

.Lvector_loop:
    cmp     rcx, rax
    jge     .Lscalar_loop         # exit vector loop when i ≥ n&~3

    vmovupd ymm1, (%rsi, rcx, 8)  # load 4 doubles from x[i]
    vmulpd  ymm1, ymm1, ymm0      # ymm1 = ymm1 * a
    vmovupd (%rsi, rcx, 8), ymm1  # store back to x[i]

    add     rcx, 4                # i += 4
    jmp     .Lvector_loop

.Lscalar_loop:
    cmp     rcx, rdi
    jge     .Lend                 # exit when i ≥ n

    vmovsd  xmm1, (%rsi, rcx, 8)  # load x[i]
    vmulsd  xmm1, xmm1, xmm0      # xmm1 = xmm1 * a  (low lane of xmm0)
    vmovsd  (%rsi, rcx, 8), xmm1  # store back

    inc     rcx                   # i += 1
    jmp     .Lscalar_loop

.Lend:
    vzeroupper                    # clear upper halves of ymm registers
    ret

.size scal, .-scal
