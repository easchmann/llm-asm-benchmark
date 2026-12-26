    .section .rodata
    .p2align 3
.Lc0125:
    .quad   0x3FC0000000000000    # 0.125

    .text
    .globl heat3d
    .p2align 4

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdi, %r9       # r9: tsteps counter
    movq    %rsi, %r8       # r8: n
    movq    %rdx, %r13      # r13: A
    movq    %rcx, %r14      # r14: B

    imulq   %r8, %r15       # r15: n*n

    movsd   .Lc0125(%rip), %xmm7   # xmm7: 0.125

    # n-1 in rbx for loop limits
    leaq    -1(%r8), %rbx   # rbx: n-1

    cmpq    $0, %r9
    jle     .Lend

.Ldo_t:
    # ===== Pass 1: B = f(A) =====
    movq    $1, %r10
.Li1:
    movq    $1, %r11
.Lj1:
    movq    $1, %r12
.Lk1:
    # idx = r10*r15 + r11*r8 + r12
    movq    %r10, %rax
    imulq   %r15, %rax
    movq    %r11, %rcx
    imulq   %r8, %rcx
    addq    %rcx, %rax
    addq    %r12, %rax
    # rax = idx

    # Load 7 values from A (r13)
    movsd   0(%r13, %rax, 8), %xmm0   # center

    # Use rdx? No, rdx was A but I saved it in r13. rdx is free (caller-saved).
    # Let me use rdx as a temp address register.
    movq    %rax, %rdx
    addq    %r15, %rdx
    movsd   0(%r13, %rdx, 8), %xmm1   # i+1
    subq    %r15, %rdx                # rdx = idx - n*n
    movsd   0(%r13, %rdx, 8), %xmm2   # i-1
    addq    %r15, %rdx                # rdx = idx
    addq    %r8, %rdx
    movsd   0(%r13, %rdx, 8), %xmm3   # j+1
    subq    %r8, %rdx                 # rdx = idx - n
    movsd   0(%r13, %rdx, 8), %xmm4   # j-1
    addq    %r8, %rdx                 # rdx = idx
    addq    $1, %rdx
    movsd   0(%r13, %rdx, 8), %xmm5   # k+1
    subq    $2, %rdx                  # rdx = idx - 1
    movsd   0(%r13, %rdx, 8), %xmm6   # k-1

    # Compute result = 0.125*(sum6 + 2*center)
    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm2
    addsd   %xmm6, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    mulsd   %xmm7, %xmm2

    # Store to B[idx]
    movsd   %xmm2, 0(%r14, %rax, 8)

    # Next k
    addq    $1, %r12
    cmpq    %rbx, %r12
    jle     .Lk1
    # Next j
    addq    $1, %r11
    cmpq    %rbx, %r11
    jle     .Lj1
    # Next i
    addq    $1, %r10
    cmpq    %rbx, %r10
    jle     .Li1

    # ===== Pass 2: A = f(B) =====
    movq    $1, %r10
.Li2:
    movq    $1, %r11
.Lj2:
    movq    $1, %r12
.Lk2:
    movq    %r10, %rax
    imulq   %r15, %rax
    movq    %r11, %rcx
    imulq   %r8, %rcx
    addq    %rcx, %rax
    addq    %r12, %rax

    # Load from B (r14), store to A (r13)
    movsd   0(%r14, %rax, 8), %xmm0

    movq    %rax, %rdx
    addq    %r15, %rdx
    movsd   0(%r14, %rdx, 8), %xmm1
    subq    %r15, %rdx
    movsd   0(%r14, %rdx, 8), %xmm2
    addq    %r15, %rdx
    addq    %r8, %rdx
    movsd   0(%r14, %rdx, 8), %xmm3
    subq    %r8, %rdx
    movsd   0(%r14, %rdx, 8), %xmm4
    addq    %r8, %rdx
    addq    $1, %rdx
    movsd   0(%r14, %rdx, 8), %xmm5
    subq    $2, %rdx
    movsd   0(%r14, %rdx, 8), %xmm6

    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm2
    addsd   %xmm6, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    mulsd   %xmm7, %xmm2

    movsd   %xmm2, 0(%r13, %rax, 8)

    addq    $1, %r12
    cmpq    %rbx, %r12
    jle     .Lk2
    addq    $1, %r11
    cmpq    %rbx, %r11
    jle     .Lj2
    addq    $1, %r10
    cmpq    %rbx, %r10
    jle     .Li2

    decq    %r9
    jg      .Ldo_t

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
