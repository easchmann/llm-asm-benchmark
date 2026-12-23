.text
.globl trmv
.type trmv, @function

trmv:
    # System V calling convention:
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14        # r14 = n
    movq    %rsi, %r15        # r15 = L
    movq    %rdx, %rbx        # rbx = x
    movq    %rcx, %r12        # r12 = y

    # Loop over each row i = 0 to n-1
    xorq    %r13, %r13        # i = 0

.Lrow_test:
    cmpq    %r14, %r13
    jge     .Ldone

    # For row i, compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]

    # Compute base address of row i in L: L + i*n
    movq    %r13, %rax
    imulq   %r14, %rax        # rax = i * n (offset in bytes? No, in elements)
    # Actually, we need offset in bytes: i*n*8
    # Let's redo:
    # rax = i * n
    # Then we need rax * 8 for byte offset, or use scale factor in addressing

    # Let's use a different approach:
    # row_offset_bytes = i * n * 8
    # We can compute i * n first, then multiply by 8, or use scale=8 with index=i*n

    # Let me restructure:
    # Compute i * n
    movq    %r13, %rax
    imulq   %r14, %rax        # rax = i * n (number of elements)

    # Now we need to access L + i*n*8
    # We can use: movsd (L + rax*8), but we can't scale by rax directly
    # Instead, compute byte offset:
    leaq    0(%rax), %rax    # just to ensure rax is set (it already is)
    movq    %rax, %rax
    # Actually, let's multiply by 8:
    # rax = i * n
    # byte_offset = rax * 8
    # We can do: shl or imul by 8
    # But we can use: movsd (%r15, %rax, 8) if rax = i*n
    # That works! Because the scale factor 8 is applied to rax

    # So: L_ptr = r15 + rax*8 where rax = i*n
    # But wait, rax = i*n, so rax*8 = i*n*8, which is correct

    # Now inner loop for j = 0 to i:
    # L[i*n + j] is at L + (i*n + j)*8 = L + i*n*8 + j*8
    # So base address for the row is L + i*n*8, then add j*8

    # Let's set rsi to point to the start of row i in L
    leaq    (%r15, %rax, 8), %r11  # r11 = &L[i*n]

    # Accumulate sum in xmm0
    xorps   %xmm0, %xmm0

    # Inner loop: j = 0 to i
    xorq    %rcx, %rcx          # j = 0

.Linner:
    # Load L[i*n + j] = L + i*n*8 + j*8
    movsd   (%r11, %rcx, 8), %xmm1
    # Load x[j]
    movsd   (%rbx, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %r13, %rcx
    jle     .Linner

    # Store y[i]
    movsd   %xmm0, (%r12, %r13, 8)

    incq    %r13
    jmp     .Lrow_test

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmv, .-trmv
