    .globl jacobi1d
    .text

    .section .rodata
    .align 32
.Lone_third_vec:
    .double 0x3FD5555555555555, 0x3FD5555555555555
    .double 0x3FD5555555555555, 0x3FD5555555555555
    .double 0x3FD5555555555555, 0x3FD5555555555555
    .double 0x3FD5555555555555, 0x3FD5555555555555
.Lone_third_scalar:
    .double 0x3FD5555555555555

    .section .text
    .align 16
jacobi1d:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r14          # r14 = tsteps
    mov    %rsi, %rbx          # rbx = n
    mov    %rdx, %r12          # r12 = A
    mov    %rcx, %r13          # r13 = B

    lea    -2(%rbx), %rbp      # rbp = n - 2 (interior element count)
    mov    %rbp, %r15
    shr    $3, %r15            # r15 = (n-2) / 8 (number of 256-bit blocks)

    vmovapd .Lone_third_vec(%rip), %ymm0

.Ltsteps:
    # ===== Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 =====
    lea    8(%r12), %rax       # rax = &A[1]
    lea    8(%r13), %rcx       # rcx = &B[1]
    mov    %r15, %rdx
.Lp1_main:
    vloadupd -8(%rax), %ymm1
    vloadupd  (%rax), %ymm2
    vloadupd  8(%rax), %ymm3
    vaddpd   %ymm2, %ymm1, %ymm1
    vaddpd   %ymm3, %ymm1, %ymm1
    vmulpd   %ymm0, %ymm1, %ymm1
    vstoreupd %ymm1, (%rcx)
    add    $64, %rax
    add    $64, %rcx
    dec    %rdx
    jne    .Lp1_main

    mov    %rbp, %rdx
    and    $7, %rdx
.Lp1_rem:
    test   %rdx, %rdx
    jz     .Lp1_done
    movsd  -8(%rax), %xmm1
    addsd   (%rax), %xmm1
    addsd   8(%rax), %xmm1
    vmulsd .Lone_third_scalar(%rip), %xmm1, %xmm1
    storesd %xmm1, (%rcx)
    add    $8, %rax
    add    $8, %rcx
    dec    %rdx
    jmp    .Lp1_rem
.Lp1_done:

    # ===== Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 =====
    lea    8(%r13), %rax       # rax = &B[1]
    lea    8(%r12), %rcx       # rcx = &A[1]
    mov    %r15, %rdx
.Lp2_main:
    vloadupd -8(%rax), %ymm1
    vloadupd  (%rax), %ymm2
    vloadupd  8(%rax), %ymm3
    vaddpd   %ymm2, %ymm1, %ymm1
    vaddpd   %ymm3, %ymm1, %ymm1
    vmulpd   %ymm0, %ymm1, %ymm1
    vstoreupd %ymm1, (%rcx)
    add    $64, %rax
    add    $64, %rcx
    dec    %rdx
    jne    .Lp2_main

    mov    %rbp, %rdx
    and    $7, %rdx
.Lp2_rem:
    test   %rdx, %rdx
    jz     .Lp2_done
    movsd  -8(%rax), %xmm1
    addsd   (%rax), %xmm1
    addsd   8(%rax), %xmm1
    vmulsd .Lone_third_scalar(%rip), %xmm1, %xmm1
    storesd %xmm1, (%rcx)
    add    $8, %rax
    add    $8, %rcx
    dec    %rdx
    jmp    .Lp2_rem
.Lp2_done:

    dec    %r14
    jne    .Ltsteps

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
