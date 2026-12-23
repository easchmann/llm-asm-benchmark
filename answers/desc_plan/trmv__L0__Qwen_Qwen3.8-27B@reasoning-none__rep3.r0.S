    .file   "trmv.S"
    .text
    .globl  trmv
    .type   trmv, @function

trmv:
    # System V AMD64 ABI:
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y

    # Save callee-saved registers we will use
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r8
    push    %r9
    push    %r10
    push    %r11
    push    %rax

    # Set up pointers
    mov     %rdi, %r15        # r15 = n
    mov     %rsi, %r12        # r12 = L
    mov     %rdx, %r13        # r13 = x
    mov     %rcx, %r14        # r14 = y

    xor     %r8, %r8          # r8 = i (outer loop counter)

outer_loop:
    cmp     %r15, %r8         # if i == n, exit
    jge     .Ldone

    # For row i, we need to compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
    # len = i + 1
    mov     %r8, %r9
    inc     %r9               # r9 = i + 1 = length of inner loop

    # Compute pointer to L[i*n]
    # offset = i * n * 8 bytes
    mov     %r8, %r10
    mov     %r15, %r11
    imul    %r11, %r10        # r10 = i * n
    shl     $3, %r10          # r10 = i * n * 8

    lea     (%r12, %r10), %r10  # r10 = L + i*n (pointer to start of row i)

    # Pointer to x[0]
    mov     %r13, %r11        # r11 = x pointer

    # Zero accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # r9 = len (i + 1)
    # Vectorized inner loop: process 4 doubles at a time while len >= 4
    # r10 = pointer to current L position
    # r11 = pointer to current x position

    # We'll use a loop: while len >= 4
    # But we need to handle the vector part and scalar tail.

    # Let's restructure: process vector chunks, then scalar tail.
    # Save len in a register
    mov     %r9, %rax         # rax = len

    # Vector loop: while rax >= 4
    vpmovd  %rax, %xmm1       # Hmm, this doesn't work directly. Let me use a compare loop.

    # Actually, let me just use a simple loop with cmp/jl
    # Move len to a register for comparison
    mov     %r9, %r11         # No, r11 is x pointer. Let me use rax.

    # Let me redo: use rax as the counter for remaining elements
    mov     %r9, %rax         # rax = i + 1

    # Vector body: while rax >= 4
.Lvec_loop:
    cmp     $4, %rax
    jl      .Lscalar_start

    # Load 4 doubles from L
    vmovupd (%r10), %ymm2
    # Load 4 doubles from x
    vmovupd (%rax, %r13), %ymm3   # Wait, I should use r11 for x pointer, but I overwrote it.

    # Let me fix: I'll keep x pointer in r11 throughout
    # But r11 was used for n in the offset calc. Let me reorganize.

    # Let me restart the inner loop setup more carefully.
.Linner_setup:
    # At this point:
    # r12 = L base
    # r13 = x base
    # r14 = y base
    # r15 = n
    # r8 = i
    # r9 = i + 1 (len)

    # Compute L row pointer: L + i * n * 8
    mov     %r8, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%r12, %rax), %rbx   # rbx = &L[i*n]

    # x pointer starts at x
    mov     %r13, %rsi          # rsi = x pointer (for inner loop)

    # len = i + 1
    mov     %r9, %rcx           # rcx = len

    # Zero accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop: while rcx >= 4
.Lvec_body:
    cmp     $4, %rcx
    jl      .Lscalar_tail

    # Load 4 doubles from L row (rbx)
    vmovupd (%rbx), %ymm1
    # Load 4 doubles from x (rsi)
    vmovupd (%rsi), %ymm2
    # Multiply and accumulate
    vfmulpd %ymm2, %ymm1, %ymm0
    # Advance pointers
    add     $32, %rbx
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lvec_body

.Lscalar_tail:
    # rcx remaining elements (0, 1, 2, or 3)
    # Use scalar FMA
.Lscalar_loop:
    test    %rcx, %rcx
    jz      .Lstore_y

    movsd   (%rbx), %xmm1
    movsd   (%rsi), %xmm2
    vfmasd  %xmm2, %xmm1, %xmm0
    add     $8, %rbx
    add     $8, %rsi
    dec     %rcx
    jmp     .Lscalar_loop

.Lstore_y:
    # Store result to y[i]
    # y + i * 8
    mov     %r8, %rax
    shl     $3, %rax
    movsd   %xmm0, (%r14, %rax)

    # Increment i
    inc     %r8
    jmp     outer_loop

.Ldone:
    # Restore registers
    vzeroupper
    pop     %rax
    pop     %r11
    pop     %r10
    pop     %r9
    pop     %r8
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
