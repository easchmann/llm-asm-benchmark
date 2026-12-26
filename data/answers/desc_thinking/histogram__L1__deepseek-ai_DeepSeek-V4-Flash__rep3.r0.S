.globl histogram
.text

histogram:
    # Arguments:
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Initialize hist[] to zero
    xor %eax, %eax
    mov %rdx, %r8                # r8 = nbins
    test %r8, %r8
    jz .Ldone                    # if nbins == 0, skip loop
    xor %r9, %r9
    mov %rdx, %r9                # r9 = nbins (for loop counter)
    xor %r10, %r10               # r10 = 0
    mov %r9, %r10                # r10 = nbins for zeroing
    xor %r11, %r11

    # Zero all elements using vectorized stores (SSE2)
    xor %eax, %eax
    mov %rdx, %rcx               # Save hist pointer to rdi stuff (but we clobber rcx)
    # We'll do scalar zero for simplicity but can vectorize if desired
    # Scalar zeroing for correctness
    mov %rdx, %r11               # r11 = nbins
    xor %eax, %eax
.Lzero_loop:
    test %r11, %r11
    jz .Lzero_done
    movq $0, (%rcx)
    add $8, %rcx
    dec %r11
    jmp .Lzero_loop
.Lzero_done:

    # Process data array
    mov %rdi, %r12               # r12 = n (loop counter)
    mov %rsi, %r13               # r13 = data pointer
    mov %rdx, %r14               # r14 = nbins
    mov %rcx, %r15               # r15 = hist pointer (already advanced, need to reset)
    # Reset hist pointer: it was advanced during zeroing, need to go back
    sub $8, %r15                 # We went one extra? No, we advanced nbins*8.
    # Better: save original hist pointer before zeroing
    # Let's redo properly: save hist pointer in r15

    # Use r15 for hist base
    mov %rcx, %r15               # Note: this is wrong because rcx was clobbered in zeroing.
    # Correction:
    # At entry, rcx = hist. We need to keep it.
    # We'll use different registers:
    # r11 = nbins (count), r12 = n, r13 = data, r14 = hist base.
    # Let's restructure:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    # Actually, let's rewrite cleanly:

.globl histogram
.text
histogram:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdx, %r11               # r11 = nbins
    mov %rcx, %r12               # r12 = hist base
    
    # Zero the histogram
    xor %eax, %eax
    mov %r11, %rbx
.Lzero_loop:
    test %rbx, %rbx
    jz .Lzero_done
    movq $0, (%r12)
    add $8, %r12
    dec %rbx
    jmp .Lzero_loop
.Lzero_done:
    # Note: r12 now points past the end of hist. We need to restore base.
    sub $8, %r12
    # Actually, we moved r12 by nbins*8 total. To get base back:
    # sub (nbins*8) from r12. But we don't have nbins anymore in rbx.
    # Use r11 to multiply.
    # Keep it simple: save base in another register.
    # Let's use r13 for base.

    # Rewrite:

.globl histogram
.text
histogram:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdx, %r11               # r11 = nbins
    mov %rcx, %r13               # r13 = hist base
    
    # Zero the histogram
    xor %eax, %eax
    mov %r11, %rbx
    mov %r13, %r12               # r12 will be the moving pointer
.Lzero_loop:
    test %rbx, %rbx
    jz .Lzero_done
    movq $0, (%r12)
    add $8, %r12
    dec %rbx
    jmp .Lzero_loop
.Lzero_done:
    # r12 now past end, we don't care, we have r13 base.

    # Process data
    mov %rdi, %r14               # r14 = n
    mov %rsi, %r15               # r15 = data pointer

    # Counter loop
    xor %ecx, %ecx               # i = 0
.Lloop:
    cmp %r14, %rcx
    jge .Ldone
    mov (%r15,%rcx,8), %rax      # data[i]
    mov %rax, %rdx               # index
    # Now inc hist[data[i]]
    # r13 points to hist base, need to multiply index by 8
    mov %rdx, %rbx
    shl $3, %rbx                 # *8
    add %r13, %rbx               # address of hist[data[i]]
    incq (%rbx)
    inc %rcx
    jmp .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
