.globl fft
.text

fft:
    # Arguments: rdi=n, rsi=tw, rdx=x, rcx=y
    
    # Base case: n == 1
    cmp $1, %rdi
    jne .fft_recursive
    
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret

.fft_recursive:
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = tw
    mov %rdx, %r14          # r14 = x
    mov %rcx, %r15          # r15 = y
    
    # Compute n/2
    mov %r12, %rax
    shr $1, %rax            # rax = n/2
    mov %rax, %r11          # r11 = n/2
    
    # Allocate space for even_x, even_y, odd_x, odd_y
    # Each array needs (n/2)*16 bytes
    mov %rax, %rbx
    shl $4, %rbx            # rbx = (n/2) * 16
    
    mov %rbx, %r8
    shl $2, %r8             # r8 = 4*rbx bytes needed
    sub %r8, %rsp
    
    # Copy even-indexed elements from x to even_x
    xor %rcx, %rcx
.even_copy_loop:
    cmp %r11, %rcx
    jge .odd_copy_start
    
    mov %rcx, %rax
    shl $5, %rax            # rax = rcx * 32 (offset to x[2*rcx])
    
    movsd (%r14,%rax), %xmm0
    movsd 8(%r14,%rax), %xmm1
    
    mov %rcx, %rax
    shl $4, %rax            # rax = rcx * 16
    
    movsd %xmm0, (%rsp,%rax)
    movsd %xmm1, 8(%rsp,%rax)
    
    inc %rcx
    jmp .even_copy_loop

.odd_copy_start:
    xor %rcx, %rcx
.odd_copy_loop:
    cmp %r11, %rcx
    jge .call_even_fft
    
    mov %rcx, %rax
    shl $5, %rax
    add $16, %rax           # Offset to x[4*rcx + 2]
    
    movsd (%r14,%rax), %xmm0
    movsd 8(%r14,%rax), %xmm1
    
    mov %rcx, %rax
    shl $4, %rax
    add %rbx, %rax
    add %rbx, %rax          # Offset = 2*rbx + rcx*16
    
    movsd %xmm0, (%rsp,%rax)
    movsd %xmm1, 8(%rsp,%rax)
    
    inc %rcx
    jmp .odd_copy_loop

.call_even_fft:
    # Call fft(n/2, tw, even_x, even_y)
    mov %r11, %rdi          # n/2
    mov %r13, %rsi          # tw
    mov %rsp, %rdx          # even_x
    lea (%rsp,%rbx), %rcx   # even_y = rsp + rbx
    
    push %rbx
    push %r8
    call fft
    pop %r8
    pop %rbx

.call_odd_fft:
    # Call fft(n/2, tw, odd_x, odd_y)
    mov %r11, %rdi          # n/2
    mov %r13, %rsi          # tw
    lea (%rsp,%rbx,2), %rdx # odd_x = rsp + 2*rbx
    lea (%rsp,%rbx,4), %rcx # odd_y = rsp + 4*rbx
    
    push %rbx
    call fft
    pop %rbx

.combine_results:
    xor %rcx, %rcx
.combine_loop:
    cmp %r12, %rcx
    jge .combine_done
    
    # k = rcx, m = rcx % (n/2)
    mov %rcx, %rax
    xor %edx, %edx
    div %r11                # rax = k / (n/2), edx = k % (n/2)
    mov %rdx, %r9           # r9 = m
    
    # Get twiddle factor: tw[m]
    mov %r9, %r10
    shl $4, %r10
    movsd (%r13,%r10), %xmm2
    movsd 8(%r13,%r10), %xmm3
    
    # Get even_y[m]
    mov %r9, %r10
    shl $4, %r10
    add %rbx, %r10          # Add rbx to get even_y offset
    movsd (%rsp,%r10), %xmm4
    movsd 8(%rsp,%r10), %xmm5
    
    # Get odd_y[m]
    mov %r9, %r10
    shl $4, %r10
    add %rbx, %r10
    add %rbx, %r10
    add %rbx, %r10          # Add 3*rbx total for odd_y
    movsd (%rsp,%r10), %xmm6
    movsd 8(%rsp,%r10), %xmm7
    
    # Complex multiply: tw * odd_y
    movsd %xmm2, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm3, %xmm1
    mulsd %xmm7, %xmm1
    subsd %xmm1, %xmm0
    
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm8
    
    # Check if first or second half
    test %rax, %rax
    jz .combine_add
    
    # Second half: subtract
    subsd %xmm0, %xmm4
    subsd %xmm8, %xmm5
    jmp .combine_store
    
.combine_add:
    # First half: add
    addsd %xmm0, %xmm4
    addsd %xmm8, %xmm5
    
.combine_store:
    mov %rcx, %rax
    shl $4, %rax
    
    movsd %xmm4, (%r15,%rax)
    movsd %xmm5, 8(%r15,%rax)
    
    inc %rcx
    jmp .combine_loop

.combine_done:
    add %r8, %rsp
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
