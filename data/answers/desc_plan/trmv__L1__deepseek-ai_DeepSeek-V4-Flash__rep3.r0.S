    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Save callee-saved registers we use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y

    # Move arguments to callee-saved registers for persistence
    movq    %rdi, %rbx       # n
    movq    %rsi, %rbp       # L base
    movq    %rdx, %r12       # x base
    movq    %rcx, %r13       # y base

    # Compute byte stride for row advancement: n * 8
    leaq    (%rbx,%rbx,8), %r11   # r11 = n*9  (not right)
    # Actually compute n*8 properly:
    movq    %rbx, %r11
    shlq    $3, %r11               # r11 = n*8 bytes per row

    # Initialize row pointer to first row: L
    movq    %rbp, %r14             # r14 = current row pointer

    xorl    %r8d, %r8d             # i = 0

.Louter_loop:
    cmpq    %rbx, %r8              # if i >= n, done
    jge     .Ldone

    # Row length (i+1) in elements
    leaq    1(%r8), %r15           # r15 = i+1

    # Initialize vector accumulator to zero
    vxorps  %ymm0, %ymm0, %ymm0    # ymm0 = 0 (4 doubles)

    # Inner loop over j = 0 .. i (scalar / vector)
    xorl    %r9d, %r9d             # j = 0

    # Process full 4-element vectors while j+4 <= r15
.Lvector_loop:
    leaq    4(%r9), %rax
    cmpq    %r15, %rax
    jg      .Lvector_done

    # Load 4 doubles from L + row_pointer + j*8
    vmovupd (%r14,%r9,8), %ymm1
    # Load 4 doubles from x + j*8
    vmovupd (%r12,%r9,8), %ymm2
    # Accumulate: ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0

    addq    $4, %r9
    jmp     .Lvector_loop

.Lvector_done:
    # Remainder: process 2 doubles if rem >= 2
    movq    %r15, %rax
    subq    %r9, %rax              # rax = rem
    cmpq    $2, %rax
    jl      .Lrem_less_2

    # Process 2 doubles with SSE
    vmovupd (%r14,%r9,8), %xmm1
    vmovupd (%r12,%r9,8), %xmm2
    vfmadd231pd %xmm2, %xmm1, %xmm0   # xmm0 += xmm1 * xmm2
    addq    $2, %r9

.Lrem_less_2:
    # Process remaining scalar elements (0 or 1)
    cmpq    %r15, %r9
    jge     .Lremainder_done

    # Scalar multiply-add
    vmovsd  (%r14,%r9,8), %xmm1
    vmovsd  (%r12,%r9,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

.Lremainder_done:
    # Horizontal sum of ymm0 (4 doubles) to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = low + high (2 doubles sum)
    vhaddpd %xmm0, %xmm0, %xmm0    # horizontal add within 128-bit
    # Now xmm0[0] contains the sum

    # Store y[i] = this sum
    vmovsd  %xmm0, (%r13,%r8,8)

    # Advance row pointer by n*8 bytes
    addq    %r11, %r14

    # Increment i
    incq    %r8
    jmp     .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size trmv, .-trmv
