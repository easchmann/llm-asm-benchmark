    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp

    # Preserve callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    movq    %rdi, %r12    # r12 = tsteps
    movq    %rsi, %r13    # r13 = n
    movq    %rdx, %r14    # r14 = A
    movq    %rcx, %r15    # r15 = B

    vmovddup .LC0(%rip), %ymm5  # ymm5 = 0.125 (broadcast)
    vmovddup .LC1(%rip), %ymm6  # ymm6 = 2.0 (broadcast)

    # Precompute n^2
    movq    %r13, %r8
    imul    %r8, %r8      # r8 = n^2

    # Compute bounds
    leaq    -1(%r8), %r9   # r9 = n^2 - 1
    movq    %r8, %r10
    subq    %r13, %r10     # r10 = n^2 - n

    movq    %r8, %rax
    imul    %r13, %rax     # rax = n^3
    dec     %rax           # rax = n^3 - 1
    movq    %rax, %r11     # r11 = Limit

.Ltime_loop:
    testq   %r12, %r12
    jle     .Ldone

    # ===== PASS 1: A -> B =====
    xorq    %rdi, %rdi     # rdi = index

.Lpass1_k:
    cmpq    %r11, %rdi
    jge     .Lpass1_done

    movq    %rdi, %rax
    xorq    %rdx, %rdx
    divq    %r8            # rax = plane, rdx = offset in plane

    cmpq    %r10, %rdx     # offset >= n^2 - n (j=n-1)
    jge     .Lpass1_next
    cmpq    %r13, %rdx     # offset < n (j=0)
    jb      .Lpass1_next

    # Compute
    leaq    (%r14, %rdi, 8), %rsi  # rsi = &A[index]

    vmovsd  (%rsi), %xmm0               # C
    vmulsd  .LC2(%rip), %xmm0, %xmm0    # 2.0 * C

    vmovsd  8(%rsi), %xmm1              # k+1
    vmovsd  -8(%rsi), %xmm2             # k-1
    vaddsd  %xmm2, %xmm1, %xmm1         # k+1 + k-1
    vsubsd  %xmm0, %xmm1, %xmm1         # (k+1+k-1) - 2C

    vmovsd  8(%rsi, %r13), %xmm2        # j+1
    vmovsd  -8(%rsi, %r13), %xmm3       # j-1
    vaddsd  %xmm3, %xmm2, %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2

    vmovsd  8(%rsi, %r8), %xmm3         # i+1
    vmovsd  -8(%rsi, %r8), %xmm4        # i-1
    vaddsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1

    vmulsd  .LC0(%rip), %xmm1, %xmm1
    vaddsd  (%rsi), %xmm1, %xmm1

    vmovsd  %xmm1, (%r15, %rdi, 8)      # store to B

.Lpass1_next:
    addq    $1, %rdi
    jmp     .Lpass1_k

.Lpass1_done:
    # ===== PASS 2: B -> A =====
    xorq    %rdi, %rdi

.Lpass2_k:
    cmpq    %r11, %rdi
    jge     .Lpass2_done

    movq    %rdi, %rax
    xorq    %rdx, %rdx
    divq    %r8

    cmpq    %r10, %rdx
    jge     .Lpass2_next
    cmpq    %r13, %rdx
    jb      .Lpass2_next

    leaq    (%r15, %rdi, 8), %rsi      # rsi = &B[index]

    vmovsd  (%rsi), %xmm0
    vmulsd  .LC2(%rip), %xmm0, %xmm0

    vmovsd  8(%rsi), %xmm1
    vmovsd  -8(%rsi), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1

    vmovsd  8(%rsi, %r13), %xmm2
    vmovsd  -8(%rsi, %r13), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2

    vmovsd  8(%rsi, %r8), %xmm3
    vmovsd  -8(%rsi, %r8), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1

    vmulsd  .LC0(%rip), %xmm1, %xmm1
    vaddsd  (%rsi), %xmm1, %xmm1

    vmovsd  %xmm1, (%r14, %rdi, 8)      # store to A

.Lpass2_next:
    addq    $1, %rdi
    jmp     .Lpass2_k

.Lpass2_done:
    decq    %r12
    jmp     .Ltime_loop

.Ldone:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .quad   0x3fc0000000000000  # 0.125
.LC1:
    .quad   0x4000000000000000  # 2.0
.LC2:
    .quad   0x4000000000000000  # 2.0
