.globl histogram
.type histogram, @function
histogram:
    # System V AMD64 ABI calling convention:
    # RDI = n (number of elements in data)
    # RSI = data (const long *data)
    # RDX = nbins (number of bins)
    # RCX = hist (long *hist)

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # R15 = n (original count, will be modified)
    movq    %rdi, %r15
    # R14 = data pointer
    movq    %rsi, %r14
    # R13 = nbins
    movq    %rdx, %r13
    # R12 = hist base
    movq    %rcx, %r12

    # Zero out histogram array (nbins elements)
    # RDI = hist, RSI = 0, RDX = nbins * 8
    movq    %r12, %rdi
    xorl    %esi, %esi
    movq    %r13, %rdx
    salq    $3, %rdx          # multiply nbins by 8 (size of long)
    call    memset@PLT        # use libc memset for fast zeroing

    # Check if n == 0 (though problem states n >= 1)
    testq   %r15, %r15
    jz      .Ldone

    # Compute number of 8-element chunks and remainder
    movq    %r15, %rax
    shrq    $3, %rax          # rax = n / 8 (chunk count)
    movq    %r15, %rcx
    andq    $7, %rcx          # rcx = n % 8 (remainder)

    # Process 8 elements per iteration (unrolled scalar loop)
    testq   %rax, %rax
    jz      .Lremainder_loop

    # R15 will be used as chunk counter
    movq    %rax, %r15

.Lchunk_loop:
    # Load 8 indices from data (64 bytes)
    movq    (%r14), %r8
    movq    8(%r14), %r9
    movq    16(%r14), %r10
    movq    24(%r14), %r11
    movq    32(%r14), %rbp
    movq    40(%r14), %rbx
    movq    48(%r14), %rcx
    movq    56(%r14), %rsi
    addq    $64, %r14         # advance data pointer by 8*8=64 bytes

    # Increment histogram bins (each index * 8 for byte offset)
    incq    (%r12,%r8,8)
    incq    (%r12,%r9,8)
    incq    (%r12,%r10,8)
    incq    (%r12,%r11,8)
    incq    (%r12,%rbp,8)
    incq    (%r12,%rbx,8)
    incq    (%r12,%rcx,8)
    incq    (%r12,%rsi,8)

    decq    %r15
    jnz     .Lchunk_loop

.Lremainder_loop:
    # Process remaining 0-7 elements
    testq   %rcx, %rcx
    jz      .Ldone

.Lrem_loop:
    movq    (%r14), %r8
    addq    $8, %r14
    incq    (%r12,%r8,8)
    decq    %rcx
    jnz     .Lrem_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size histogram, .-histogram
