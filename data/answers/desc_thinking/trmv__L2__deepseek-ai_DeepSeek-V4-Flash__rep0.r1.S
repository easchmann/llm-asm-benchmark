    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r8          # n = r8
    testq %r8, %r8
    jle .Ldone              # if n <= 0, return

    # Zero out y[0..n-1]
    xorl %eax, %eax
    movq %rcx, %r10         # r10 = y
    movq %r8, %r11          # r11 = n
.Lzero:
    testq %r11, %r11
    je .Lzero_done
    movq $0, (%r10)         # store 0.0 as 64-bit zero
    addq $8, %r10
    decq %r11
    jmp .Lzero
.Lzero_done:

    # Outer loop over rows i = 0..n-1
    xorq %rbx, %rbx         # i = 0
.Lrow_loop:
    cmpq %r8, %rbx
    jge .Ldone

    # Accumulate sum in xmm0
    xorpd %xmm0, %xmm0      # sum = 0.0

    # Inner loop j = 0..i
    xorq %r12, %r12         # j = 0
.Lcol_loop:
    cmpq %rbx, %r12
    jg .Lrow_done

    # Address L[i*n + j]
    movq %rbx, %rax
    imulq %r8, %rax         # i*n
    addq %r12, %rax         # i*n + j
    shlq $3, %rax           # *8

    # Load L[i*n+j]
    movsd (%rsi,%rax), %xmm1
    # Load x[j]
    movsd (%rdx,%r12,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r12
    jmp .Lcol_loop

.Lrow_done:
    # Store sum to y[i]
    movsd %xmm0, (%rcx,%rbx,8)

    incq %rbx
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size trmv, .-trmv
