    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Save callee-saved registers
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

    # Inner loop over j = 0 .. i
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
    # Horizontal sum of ymm0 to get partial result
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = low + high (2 doubles sum)
    vhaddpd %xmm0, %xmm0, %xmm0    # horizontal add within 128-bit
    # Now xmm0[0] contains the partial sum from vector loop

    # Process remaining elements (0 to 3)
.Lremainder:
    cmpq    %r15, %r9
    jge     .Lstore_result

    # Scalar multiply-add for one element
    vmovsd  (%r14,%r9,8), %xmm1
    vmovsd  (%r12,%r9,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0    # accumulate in xmm0

    addq    $1, %r9
    jmp     .Lremainder

.Lstore_result:
    # Store y[i] = final sum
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
