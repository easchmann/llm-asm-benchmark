    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

.macro SWEEP src, dst, id
    movq    $1, %r12                    # i = 1
.Li\id:
    movq    $1, %r13                    # j = 1
.Lj\id:
    movq    %r12, %rbp
    imulq   %rsi, %rbp                  # i*n
    addq    %r13, %rbp                  # i*n + j
    imulq   %rsi, %rbp                  # (i*n+j)*n
    incq    %rbp                        # +1 (k = 1)
    shlq    $3, %rbp                    # bytes
    leaq    (\src,%rbp), %r11           # src pointer
    leaq    (\dst,%rbp), %rax           # dst pointer
    movq    %r10, %rbx                  # count = n-2
    cmpq    $4, %rbx
    jb      .Ltail\id
.Lvec\id:
    vmovupd (%r11), %ymm0               # c
    vaddpd  %ymm0, %ymm0, %ymm1         # 2c
    vmovupd (%r11,%r9), %ymm2           # A[i+1]
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r11,%r15), %ymm2, %ymm2   # + A[i-1]
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd (%r11,%r8), %ymm3           # A[j+1]
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r11,%r14), %ymm3, %ymm3   # + A[j-1]
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd 8(%r11), %ymm4              # A[k+1]
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%r11), %ymm4, %ymm4      # + A[k-1]
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %r11
    addq    $32, %rax
    subq    $4, %rbx
    cmpq    $4, %rbx
    jae     .Lvec\id
.Ltail\id:
    testq   %rbx, %rbx
    jz      .Lrowdone\id
.Lsc\id:
    vmovsd  (%r11), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1
    vmovsd  (%r11,%r9), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r11,%r15), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vmovsd  (%r11,%r8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r11,%r14), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vmovsd  8(%r11), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%r11), %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %r11
    addq    $8, %rax
    decq    %rbx
    jnz     .Lsc\id
.Lrowdone\id:
    incq    %r13
    cmpq    %r10, %r13
    jbe     .Lj\id
    incq    %r12
    cmpq    %r10, %r12
    jbe     .Li\id
.endm

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movabsq $0x3FC0000000000000, %rax   # 0.125
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

    leaq    0(,%rsi,8), %r8             # n*8 (row stride)
    movq    %r8, %r9
    imulq   %rsi, %r9                   # n*n*8 (plane stride)
    movq    %r8, %r14
    negq    %r14                        # -row stride
    movq    %r9, %r15
    negq    %r15                        # -plane stride
    leaq    -2(%rsi), %r10              # n-2

.Ltloop:
    SWEEP   %rdx, %rcx, 0
    SWEEP   %rcx, %rdx, 1
    decq    %rdi
    jnz     .Ltloop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
