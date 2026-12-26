.globl fft
.text
fft:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $24, %rsp           # 8 bytes alignment padding
    and $-16, %rsp          # Ensure 16-byte alignment for calls
    
    # Arguments: rdi=n, rsi=tw, rdx=x, rcx=y
    mov %rdi, %r12          # n
    mov %rsi, %r13          # tw
    mov %rdx, %r14          # x
    mov %rcx, %r15          # y
    
    cmp $1, %r12
    je .L_base_case
    
    # Allocate space for even and odd arrays: 2 * (n/2) * 8 bytes each
    mov %r12, %rax
    shr $1, %rax            # n/2
    mov %rax, %rbx
    shl $4, %rbx            # rbx = n/2 * 16 (2 arrays, n/2 doubles each)
    sub %rbx, %rsp
    and $-16, %rsp
    
    mov %rsp, %r8           # even array
    lea (%r8,%rax,8), %r9   # odd array = even + n/2*8
    
    # Split input into even and odd indexed elements
    xor %rcx, %rcx
.L_split:
    cmp %r12, %rcx
    jge .L_split_done
    
    mov %rcx, %rsi
    shr $1, %rsi            # index in half-size array
    
    test $1, %rcx
    jz .L_split_even
    
    # Odd index: store in odd array
    movsd (%r14,%rcx,8), %xmm0
    movsd 8(%r14,%rcx,8), %xmm1
    movsd %xmm0, (%r9,%rsi,8)
    movsd %xmm1, 8(%r9,%rsi,8)
    jmp .L_split_next
    
.L_split_even:
    # Even index: store in even array
    movsd (%r14,%rcx,8), %xmm0
    movsd 8(%r14,%rcx,8), %xmm1
    movsd %xmm0, (%r8,%rsi,8)
    movsd %xmm1, 8(%r8,%rsi,8)
    
.L_split_next:
    inc %rcx
    jmp .L_split
    
.L_split_done:
    mov %r12, %rax
    shr $1, %rax            # n/2
    
    # Recursive call for even elements
    # fft(n/2, tw, even_array, y_temp1)
    mov %rax, %rdi
    mov %r13, %rsi
    mov %r8, %rdx
    mov %r15, %rcx
    call fft
    
    # Recursive call for odd elements
    # fft(n/2, tw, odd_array, y_temp2)
    mov %rax, %rdi
    mov %r13, %rsi
    mov %r9, %rdx
    lea (%r15,%rax,8), %rcx
    call fft
    
    # Combine results
    mov %r12, %rax
    shr $1, %rax            # n/2
    xor %rcx, %rcx
    
.L_combine:
    cmp %rax, %rcx
    jge .L_combine_end
    
    # Load Y_even[k]
    movsd (%r15,%rcx,8), %xmm0
    movsd 8(%r15,%rcx,8), %xmm1
    
    # Load Y_odd[k]
    lea (%r15,%rax,8), %rbx
    movsd (%rbx,%rcx,8), %xmm2
    movsd 8(%rbx,%rcx,8), %xmm3
    
    # Load twiddle factor tw[k]
    movsd (%r13,%rcx,8), %xmm4
    movsd 8(%r13,%rcx,8), %xmm5
    
    # Compute tw[k] * Y_odd[k]
    # real = xmm2*xmm4 - xmm3*xmm5
    # imag = xmm2*xmm5 + xmm3*xmm4
    movapd %xmm2, %xmm6
    mulsd %xmm4, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6     # real part
    
    movapd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    movapd %xmm3, %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7     # imag part
    
    # Y[k] = Y_even[k] + tw[k]*Y_odd[k]
    movapd %xmm0, %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, (%r15,%rcx,8)
    
    movapd %xmm1, %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm8, 8(%r15,%rcx,8)
    
    # Y[k+n/2] = Y_even[k] - tw[k]*Y_odd[k]
    mov %rcx, %rbx
    add %rax, %rbx
    movapd %xmm0, %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm8, (%r15,%rbx,8)
    
    movapd %xmm1, %xmm8
    subsd %xmm7, %xmm8
    movsd %xmm8, 8(%r15,%rbx,8)
    
    inc %rcx
    jmp .L_combine
    
.L_combine_end:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.L_base_case:
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
