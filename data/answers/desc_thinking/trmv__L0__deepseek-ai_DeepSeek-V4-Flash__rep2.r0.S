    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Register usage:
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y
    # r8  = row offset helper
    # r9  = column counter
    # r10 = row counter
    # r11 = computed row pointer
    # r12 = computed element pointer (callee-saved)
    # r13 = row size (callee-saved)
    # xmm0 = accumulator

    push   %r12
    push   %r13
    xor    %r10, %r10          # i = 0

.Louter_loop:
    cmp    %rdi, %r10
    jge    .Ldone               # if (i >= n) done

    # Compute row pointer: L + i*n
    mov    %r10, %rax
    imul   %rdi, %rax           # rax = i*n
    lea    (%rsi,%rax,8), %r11  # r11 = &L[i*n]

    # Initialize y[i] = 0.0 and accumulate in xmm0
    xorpd  %xmm0, %xmm0
    xor    %r9, %r9             # j = 0

.Linner_loop:
    cmp    %r10, %r9
    jg     .Lstore_result       # if (j > i) exit inner loop

    # Load L[i*n + j] and x[j]
    movsd  (%r11,%r9,8), %xmm1  # L[i*n + j]
    movsd  (%rdx,%r9,8), %xmm2  # x[j]
    mulsd  %xmm2, %xmm1         # L * x
    addsd  %xmm1, %xmm0         # accumulate

    inc    %r9
    jmp    .Linner_loop

.Lstore_result:
    movsd  %xmm0, (%rcx,%r10,8) # y[i] = acc
    inc    %r10
    jmp    .Louter_loop

.Ldone:
    pop    %r13
    pop    %r12
    ret
    .size trmv, .-trmv
