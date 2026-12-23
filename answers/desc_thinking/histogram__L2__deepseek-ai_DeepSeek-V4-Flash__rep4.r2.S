.section .text
.globl histogram

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    # Save callee-saved registers we'll use
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Move arguments to callee-saved registers
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = data
    mov %rdx, %r14          # r14 = nbins
    mov %rcx, %r15          # r15 = hist

    # Clear histogram: set nbins elements to 0
    xor %eax, %eax
    mov %r14, %rcx          # rcx = nbins
    test %rcx, %rcx
    jz .L_clear_done        # if nbins == 0, skip clearing

    # Clear using SSE2: zero 2 longs at a time
    pxor %xmm0, %xmm0
    mov %rcx, %r8
    shr $1, %r8             # number of pairs
    and $1, %ecx            # remainder (0 or 1)
    je .L_clear_pairs
    
    # Clear the odd element first
    movq %xmm0, (%r15)
    add $8, %r15
    
.L_clear_pairs:
    test %r8, %r8
    jz .L_clear_done
    xor %r9, %r9            # counter for pairs
.L_clear_loop:
    movups %xmm0, (%r15,%r9,8)
    add $2, %r9
    cmp %r8, %r9
    jb .L_clear_loop
    
.L_clear_done:
    # r15 now points to end of cleared area; restore original hist pointer
    # Compute original hist = r15 - nbins*8
    mov %r15, %rax
    mov %r14, %rcx
    shl $3, %rcx            # rcx = nbins*8
    sub %rcx, %rax
    mov %rax, %r15          # r15 = original hist base

    # Process data
    test %r12, %r12
    jz .L_done              # if n == 0, nothing to do

    # r13 = data, r12 = n, r14 = nbins, r15 = hist
    xor %r8, %r8            # loop counter i = 0
    
.L_data_loop:
    mov (%r13,%r8,8), %rax  # load data[i]
    # Increment hist[data[i]]
    incq (%r15,%rax,8)
    
    inc %r8
    cmp %r12, %r8
    jb .L_data_loop

.L_done:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
