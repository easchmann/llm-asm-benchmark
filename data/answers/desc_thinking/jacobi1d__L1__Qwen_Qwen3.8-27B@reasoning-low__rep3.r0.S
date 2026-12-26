    .section .rodata
    .align 32
.Lconst_1_3:
    .quad 0x3FD5555555555555
    .quad 0x3FD5555555555555
    .quad 0x3FD5555555555555
    .quad 0x3FD5555555555555
    .quad 0x3FD5555555555555
    .quad 0x3FD5555555555555
    .quad 0x3FD5555555555555
    .quad 0x3FD5555555555555

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov     r8, rdi            # r8  = tsteps
    lea     r9, [rsi - 2]     # r9  = n - 2 (interior count)
    mov     r10, rdx           # r10 = A base
    mov     r11, rcx           # r11 = B base
    vmovapd ymm7, .Lconst_1_3  # ymm7 = 1/3 constant

.Louter:
    # ── Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ──
    lea     rax, [r10 + 8]    # rax = &A[1]
    lea     rdx, [r11 + 8]    # rdx = &B[1]
    mov     rcx, r9            # rcx = count

    mov     rsi, rcx
    shr     rsi, 2             # rsi = count / 4

.Lvec1:
    vmovupd ymm1, -8(rax)     # A[i-1 .. i+2]
    vmovupd ymm2, (rax)       # A[i   .. i+3]
    vmovupd ymm3, 8(rax)      # A[i+1 .. i+4]
    vaddpd  ymm4, ymm1, ymm2
    vaddpd  ymm4, ymm4, ymm3
    vmulpd  ymm4, ymm4, ymm7
    vmovupd (rdx), ymm4
    add     rax, $32
    add     rdx, $32
    dec     rsi
    jnz     .Lvec1

    mov     rsi, rcx
    and     rsi, 3             # rsi = count % 4

.Lscal1:
    movsd   xmm1, -8(rax)
    movsd   xmm2, (rax)
    movsd   xmm3, 8(rax)
    addsd   xmm4, xmm1, xmm2
    addsd   xmm4, xmm4, xmm3
    mulsd   xmm4, xmm4, .Lconst_1_3
    movsd   (rdx), xmm4
    add     rax, $8
    add     rdx, $8
    dec     rsi
    jnz     .Lscal1

    # ── Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ──
    lea     rax, [r11 + 8]    # rax = &B[1]
    lea     rdx, [r10 + 8]    # rdx = &A[1]
    mov     rcx, r9

    mov     rsi, rcx
    shr     rsi, 2

.Lvec2:
    vmovupd ymm1, -8(rax)
    vmovupd ymm2, (rax)
    vmovupd ymm3, 8(rax)
    vaddpd  ymm4, ymm1, ymm2
    vaddpd  ymm4, ymm4, ymm3
    vmulpd  ymm4, ymm4, ymm7
    vmovupd (rdx), ymm4
    add     rax, $32
    add     rdx, $32
    dec     rsi
    jnz     .Lvec2

    mov     rsi, rcx
    and     rsi, 3

.Lscal2:
    movsd   xmm1, -8(rax)
    movsd   xmm2, (rax)
    movsd   xmm3, 8(rax)
    addsd   xmm4, xmm1, xmm2
    addsd   xmm4, xmm4, xmm3
    mulsd   xmm4, xmm4, .Lconst_1_3
    movsd   (rdx), xmm4
    add     rax, $8
    add     rdx, $8
    dec     rsi
    jnz     .Lscal2

    dec     r8
    jnz     .Louter

    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
