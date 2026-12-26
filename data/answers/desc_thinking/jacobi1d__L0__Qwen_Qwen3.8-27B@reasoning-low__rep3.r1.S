    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .align 16

jacobi1d:
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rsi, %r12            # r12 = n
    lea -2(%rsi), %r13        # r13 = n - 2 (number of interior elements)

    # Broadcast 3.0 into ymm3 (all 4 lanes)
    vbroadcastsd .Lconst3(%rip), %ymm3

.Louter:
    # ---- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ----
    mov %r13, %r14            # r14 = remaining elements
    lea 8(%rdx), %r15         # r15 = &A[1]
    lea 8(%rcx), %rbx         # rbx  = &B[1]

.Lp1_main:
    cmp $4, %r14
    jl .Lp1_tail
    vmovupd -8(%r15), %ymm0   # A[i-1], A[i], A[i+1], A[i+2]
    vmovupd   0(%r15), %ymm1  # A[i],   A[i+1], A[i+2], A[i+3]
    vmovupd   8(%r15), %ymm2  # A[i+1], A[i+2], A[i+3], A[i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rbx)
    add $32, %r15
    add $32, %rbx
    sub $4, %r14
    jmp .Lp1_main

.Lp1_tail:
.Lp1_tail_loop:
    jbe .Lp1_done
    vmovsd -8(%r15), %xmm0
    vmovsd   0(%r15), %xmm1
    vmovsd   8(%r15), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    divsd .Lconst3(%rip), %xmm0
    movsd %xmm0, 0(%rbx)
    add $8, %r15
    add $8, %rbx
    dec %r14
    jmp .Lp1_tail_loop

.Lp1_done:

    # ---- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ----
    mov %r13, %r14
    lea 8(%rcx), %r15         # r15 = &B[1]
    lea 8(%rdx), %rbx         # rbx  = &A[1]

.Lp2_main:
    cmp $4, %r14
    jl .Lp2_tail
    vmovupd -8(%r15), %ymm0   # B[i-1], B[i], B[i+1], B[i+2]
    vmovupd   0(%r15), %ymm1  # B[i],   B[i+1], B[i+2], B[i+3]
    vmovupd   8(%r15), %ymm2  # B[i+1], B[i+2], B[i+3], B[i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rbx)
    add $32, %r15
    add $32, %rbx
    sub $4, %r14
    jmp .Lp2_main

.Lp2_tail:
.Lp2_tail_loop:
    jbe .Lp2_done
    vmovsd -8(%r15), %xmm0
    vmovsd   0(%r15), %xmm1
    vmovsd   8(%r15), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    divsd .Lconst3(%rip), %xmm0
    movsd %xmm0, 0(%rbx)
    add $8, %r15
    add $8, %rbx
    dec %r14
    jmp .Lp2_tail_loop

.Lp2_done:

    dec %rdi
    jne .Louter

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size jacobi1d, . - jacobi1d

    .section .rodata
    .align 8
.Lconst3:
    .double 3.0

    .section .note.GNU-stack, "", @progbits
