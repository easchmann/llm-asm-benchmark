    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    # Save key pointers in callee-saved registers
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x1
    movq    %rdx, %r14          # r14 = x2
    movq    %rcx, %r15          # r15 = y_1
    movq    %r8, %rbx           # rbx = y_2
    movq    %r9, %r9            # keep A in r9 for now

    # ---- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ----
    xorl    %r8d, %r8d          # r8 = i = 0
.Louter1:
    cmpq    %r12, %r8           # i < n?
    jge     .Lend1

    # Compute row pointer: A + i*n*8
    movq    %r8, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    movq    %r9, %r10           # r10 = A base (temporary)
    addq    %rax, %r10          # r10 = row pointer

    # Initialize vector accumulator ymm0 = 0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector loop: j = 0; j+4 <= n; j += 4
    xorl    %r11d, %r11d        # r11 = j = 0
    movq    %r12, %rax
    subq    $4, %rax            # r11 = n-4
    cmpq    %rax, %r11          # check if j <= n-4 initially
    jg      .Ltail1             # if n < 4, go to tail

.Lvec1:
    # Load y_1[j..j+3] into ymm1
    vmovupd (%r15,%r11,8), %ymm1
    # Load A[i*n+j .. i*n+j+3] into ymm2
    vmovupd (%r10,%r11,8), %ymm2
    # ymm0 += ymm2 * ymm1
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %r11            # j += 4
    movq    %r12, %rax
    subq    $4, %rax
    cmpq    %rax, %r11          # j <= n-4?
    jle     .Lvec1

.Ltail1:
    # Handle remaining elements (0-3)
    cmpq    %r12, %r11          # j < n?
    jge     .Lacc1

    # Use scalar accumulator in xmm0 (lower part of ymm0)
.Ltail_loop1:
    movsd   (%r10,%r11,8), %xmm2   # A[i*n+j]
    movsd   (%r15,%r11,8), %xmm1   # y_1[j]
    mulsd   %xmm1, %xmm2          # A*y_1
    addsd   %xmm2, %xmm0          # acc +=
    incq    %r11
    cmpq    %r12, %r11
    jl      .Ltail_loop1

.Lacc1:
    # Add acc to x1[i] - need to extract upper parts of ymm0 for sum
    # We'll sum all 4 parts of ymm0
    vextractf128 $1, %ymm0, %xmm1   # upper 2 doubles
    vaddpd    %xmm1, %xmm0, %xmm0   # sum low+upper parts

    # Now accumulate xmm0 to x1[i]
    leaq    (%r13,%r8,8), %rax    # &x1[i]
    movsd   (%rax), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rax)

    incq    %r8                  # i++
    jmp     .Louter1
.Lend1:

    # ---- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ----
    # Reordered: for each j (row), update all x2[i] with A[j*n+i]*y_2[j]
    xorl    %r8d, %r8d           # r8 = j = 0
.Louter2:
    cmpq    %r12, %r8
    jge     .Lend2

    # Compute row pointer: A + j*n*8
    movq    %r8, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    movq    %r9, %r10          # r10 = A base
    addq    %rax, %r10          # r10 = row pointer

    # Broadcast y_2[j] into ymm3
    movsd   (%rbx,%r8,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Inner loop over i (columns) with vectorization
    xorl    %r11d, %r11d        # r11 = i = 0
    movq    %r12, %rax
    subq    $4, %rax             # n-4
    cmpq    %rax, %r11
    jg      .Ltail2

.Lvec2:
    # Load A[j*n+i..i+3] into ymm4
    vmovupd (%r10,%r11,8), %ymm4
    # Load x2[i..i+3] into ymm5
    vmovupd (%r14,%r11,8), %ymm5
    # Update: x2[i..i+3] += ymm4 * ymm3
    vfmadd231pd %ymm3, %ymm4, %ymm5
    # Store back
    vmovupd %ymm5, (%r14,%r11,8)

    addq    $4, %r11
    movq    %r12, %rax
    subq    $4, %rax
    cmpq    %rax, %r11
    jle     .Lvec2

.Ltail2:
    # Scalar tail for remaining elements
    cmpq    %r12, %r11
    jge     .Lnext_j

.Ltail_loop2:
    movsd   (%r10,%r11,8), %xmm4   # A[j*n+i]
    movsd   (%r14,%r11,8), %xmm5  # x2[i]
    mulsd   %xmm3, %xmm4          # A*y_2[j]
    addsd   %xmm4, %xmm5          # x2[i] +=
    movsd   %xmm5, (%r14,%r11,8)
    incq    %r11
    cmpq    %r12, %r11
    jl      .Ltail_loop2

.Lnext_j:
    incq    %r8                   # j++
    jmp     .Louter2
.Lend2:

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size mvt, .-mvt
