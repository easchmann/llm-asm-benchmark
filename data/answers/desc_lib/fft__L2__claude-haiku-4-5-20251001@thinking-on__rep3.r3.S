.globl fft
.type fft, @function

fft:
    # rdi = n (size)
    # rsi = tw (twiddle factors)
    # rdx = x (input)
    # rcx = y (output)
    
    cmp $1, %rdi
    jne .Lrecursive_case
    
    # Base case: n == 1
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret
    
.Lrecursive_case:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters in callee-saved registers
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = tw
    mov %rdx, %r14           # r14 = x
    mov %rcx, %r15           # r15 = y
    
    # Calculate n/2
    mov %r12, %rax
    shr $1, %rax             # rax = n/2
    mov %rax, %rbx           # rbx = n/2
    
    # Allocate stack space for temporaries (36*n bytes, rounded up to 16-byte alignment)
    mov %r12, %rax
    imul $36, %rax
    add $15, %rax
    and $-16, %rax
    sub %rax, %rsp
    
    # Set up pointers
    mov %rsp, %r8            # r8 = x_even
    mov %rbx, %rax
    shl $4, %rax             # rax = 16*(n/2) = 8*n
    lea (%r8, %rax), %r9     # r9 = x_odd
    lea (%r9, %rax), %r10    # r10 = y_even
    lea (%r10, %rax), %r11   # r11 = y_odd
    
    # Copy even-indexed elements: x[0,4,8,...] (elements 0,2,4,...) -> x_even
    xor %rcx, %rcx
.Lcopy_even:
    cmp %rbx, %rcx
    jge .Lcopy_even_done
    
    mov %rcx, %rax
    shl $5, %rax             # rax = 32*rcx (offset to element 2*rcx)
    
    movsd (%r14, %rax), %xmm0
    movsd 8(%r14, %rax), %xmm1
    
    mov %rcx, %rsi
    shl $4, %rsi             # rsi = 16*rcx
    movsd %xmm0, (%r8, %rsi)
    movsd %xmm1, 8(%r8, %rsi)
    
    inc %rcx
    jmp .Lcopy_even
.Lcopy_even_done:
    
    # Copy odd-indexed elements: x[2,6,10,...] (elements 1,3,5,...) -> x_odd
    xor %rcx, %rcx
.Lcopy_odd:
    cmp %rbx, %rcx
    jge .Lcopy_odd_done
    
    mov %rcx, %rax
    shl $5, %rax             # rax = 32*rcx
    add $16, %rax            # rax = 32*rcx + 16 (offset to element 2*rcx+1)
    
    movsd (%r14, %rax), %xmm0
    movsd 8(%r14, %rax), %xmm1
    
    mov %rcx, %rsi
    shl $4, %rsi             # rsi = 16*rcx
    movsd %xmm0, (%r9, %rsi)
    movsd %xmm1, 8(%r9, %rsi)
    
    inc %rcx
    jmp .Lcopy_odd
.Lcopy_odd_done:
    
    # Build tw_new: every 2nd element of tw
    mov %rbx, %rax
    shr $1, %rax             # rax = n/4
    xor %rcx, %rcx
.Lcopy_tw:
    cmp %rax, %rcx
    jge .Lcopy_tw_done
    
    mov %rcx, %rsi
    shl $5, %rsi             # rsi = 32*rcx (offset to element 2*rcx in tw)
    
    movsd (%r13, %rsi), %xmm0
    movsd 8(%r13, %rsi), %xmm1
    
    mov %rbx, %rdx
    shl $4, %rdx
    lea (%r11, %rdx), %rdi   # rdi = tw_new base
    
    mov %rcx, %rdx
    shl $4, %rdx
    movsd %xmm0, (%rdi, %rdx)
    movsd %xmm1, 8(%rdi, %rdx)
    
    inc %rcx
    jmp .Lcopy_tw
.Lcopy_tw_done:
    
    # First recursive call: fft(n/2, tw_new, x_even, y_even)
    mov %rbx, %rdi
    
    mov %rbx, %rax
    shl $4, %rax
    lea (%r11, %rax), %rsi
    
    mov %r8, %rdx
    mov %r10, %rcx
    call fft
    
    # Second recursive call: fft(n/2, tw_new, x_odd, y_odd)
    mov %rbx, %rdi
    
    mov %rbx, %rax
    shl $4, %rax
    lea (%r11, %rax), %rsi
    
    mov %r9, %rdx
    mov %r11, %rcx
    call fft
    
    # Combine results using twiddle factors
    xor %rcx, %rcx
.Lcombine:
    cmp %rbx, %rcx
    jge .Lcombine_done
    
    mov %rcx, %rax
    shl $4, %rax
    
    # Load y_even[k] and y_odd[k]
    movsd (%r10, %rax), %xmm0
    movsd 8(%r10, %rax), %xmm1
    movsd (%r11, %rax), %xmm2
    movsd 8(%r11, %rax), %xmm3
    
    # Load tw[k]
    movsd (%r13, %rax), %xmm4
    movsd 8(%r13, %rax), %xmm5
    
    # Complex multiply: tw[k] * y_odd[k]
    movsd %xmm4, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm5, %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm5, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    
    # y[k] = y_even[k] + product
    movsd %xmm0, %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm1, %xmm9
    addsd %xmm7, %xmm9
    
    # y[k + n/2] = y_even[k] - product
    movsd %xmm0, %xmm10
    subsd %xmm6, %xmm10
    movsd %xmm1, %xmm11
    subsd %xmm7, %xmm11
    
    # Store results
    mov %rcx, %rax
    shl $4, %rax
    
    movsd %xmm8, (%r15, %rax)
    movsd %xmm9, 8(%r15, %rax)
    
    mov %rcx, %rdx
    add %rbx, %rdx
    shl $4, %rdx
    
    movsd %xmm10, (%r15, %rdx)
    movsd %xmm11, 8(%r15, %rdx)
    
    inc %rcx
    jmp .Lcombine
.Lcombine_done:
    
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
