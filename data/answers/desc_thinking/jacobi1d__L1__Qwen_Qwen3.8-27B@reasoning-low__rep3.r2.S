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
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    mov     %rdi, %r8            # %r8  = tsteps
    lea     -2(%rsi), %r9       # %r9  = n - 2
    mov     %rdx, %r10           # %r10 = A base
    mov     %rcx, %r11           # %r11 = B base
    vmovapd .Lconst_1_3(%rip), %ymm7

.Louter:
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    lea     8(%r10), %rax       # %rax = &A[1]
    lea     8(%r11), %rdx       # %rdx = &B[1]
    mov     %r9, %rcx           # %rcx = count

    mov     %rcx, %rsi
    shr     $2, %rsi

.Lvec1:
    vmovupd -8(%rax), %ymm1
    vmovupd (%rax), %ymm2
    vmovupd 8(%rax), %ymm3
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm4, %ymm7, %ymm4
    vmovupd %ymm4, (%rdx)
    add     $32, %rax
    add     $32, %rdx
    dec     %rsi
    jnz     .Lvec1

    mov     %rcx, %rsi
    and     $3, %rsi

.Lscal1:
    vmovsd  -8(%rax), %xmm1
    vmovsd  (%rax), %xmm2
    vmovsd  8(%rax), %xmm3
    vaddsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmulsd  .Lconst_1_3(%rip), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx)
    add     $8, %rax
    add     $8, %rdx
    dec     %rsi
    jnz     .Lscal1

    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    lea     8(%r11), %rax       # %rax = &B[1]
    lea     8(%r10), %rdx       # %rdx = &A[1]
    mov     %r9, %rcx

    mov     %rcx, %rsi
    shr     $2, %rsi

.Lvec2:
    vmovupd -8(%rax), %ymm1
    vmovupd (%rax), %ymm2
    vmovupd 8(%rax), %ymm3
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm4, %ymm7, %ymm4
    vmovupd %ymm4, (%rdx)
    add     $32, %rax
    add     $32, %rdx
    dec     %rsi
    jnz     .Lvec2

    mov     %rcx, %rsi
    and     $3, %rsi

.Lscal2:
    vmovsd  -8(%rax), %xmm1
    vmovsd  (%rax), %xmm2
    vmovsd  8(%rax), %xmm3
    vaddsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmulsd  .Lconst_1_3(%rip), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx)
    add     $8, %rax
    add     $8, %rdx
    dec     %rsi
    jnz     .Lscal2

    dec     %r8
    jnz     .Louter

    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
