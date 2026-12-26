.globl trmv
.text

trmv:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Set up registers
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = L
    mov %rdx, %r14        # r14 = x
    mov %rcx, %r15        # r15 = y

    xor %rbx, %rbx        # rbx = i = 0

outer_loop:
    cmp %r12, %rbx
    jge done

    # Compute i*n*8 (row offset in bytes)
    mov %r12, %rax
    imul %rbx, %rax
    shl $3, %rax
    mov %rax, %r8         # r8 = i*n*8

    # Zero the accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # Compute number of full 4-element chunks: (i+1)/4
    lea 1(%rbx), %rax     # rax = i+1
    mov %rax, %r9         # save i+1
    shr $2, %rax          # rax = (i+1)/4
    mov %rax, %r10        # r10 = chunk count
    test %rax, %rax
    jz scalar_remainder   # no chunks, go to scalar

    # Main AVX loop over 4-element chunks
    xor %r11, %r11        # r11 = t (chunk index)
    lea (%r13,%r8), %rax  # rax = L + i*n*8
    mov %rax, %rsi        # rsi = L pointer for this row
    mov %r14, %rdx        # rdx = x pointer

avx_loop:
    # Load 4 L values and 4 x values
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    add $32, %rsi
    add $32, %rdx
    inc %r11
    cmp %r10, %r11
    jl avx_loop

scalar_remainder:
    # Compute remainder = (i+1) % 4
    mov %r9, %rax         # rax = i+1
    and $3, %rax          # rax = (i+1) % 4
    test %rax, %rax
    jz store_result       # no remainder

    # Scalar loop for remaining elements
    mov %rax, %rcx        # rcx = remaining count
    # Starting column = (i+1) & ~3
    mov %r9, %rax         # rax = i+1
    and $-4, %rax         # rax = (i+1) & ~3
    shl $3, %rax          # byte offset
    mov %rax, %r11        # r11 = byte offset for x and L scalar

scalar_loop:
    # Load L[i*n+j] and x[j]
    mov %r13, %rax
    add %r8, %rax
    add %r11, %rax
    movsd (%rax), %xmm1
    mov %r14, %rax
    add %r11, %rax
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    add $8, %r11
    dec %rcx
    jnz scalar_loop

store_result:
    # Horizontal sum of ymm0 to get scalar
    vextractf128 $1, %ymm0, %xmm1
    addpd %xmm1, %xmm0
    vmovddup %xmm0, %xmm1
    addpd %xmm1, %xmm0
    # Now xmm0[0] contains the sum
    movsd %xmm0, (%r15,%rbx,8)

    inc %rbx
    jmp outer_loop

done:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
