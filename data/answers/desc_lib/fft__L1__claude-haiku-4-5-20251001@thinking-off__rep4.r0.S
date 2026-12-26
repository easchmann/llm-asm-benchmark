.globl fft
.type fft, @function
fft:
    # rdi = n (size)
    # rsi = tw (twiddle factors)
    # rdx = x (input)
    # rcx = y (output)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    # Store arguments
    mov %rdi, %r12       # r12 = n
    mov %rsi, %r13      # r13 = tw
    mov %rdx, %r14      # r14 = x
    mov %rcx, %r15      # r15 = y
    
    # Check if n == 1 (base case)
    cmp $1, %r12
    je .fft_base_case
    
    # For n > 1, use recursive FFT approach
    # Split into even and odd indices
    
    mov %r12, %rax
    shr $1, %rax        # rax = n/2
    
    # Allocate temporary storage for even/odd results
    mov %rsp, %rbx
    sub $16, %rsp       # Alignment
    
    # Process even indices: fft(n/2, tw, x[0,2,4...], y_even)
    mov %rax, %rdi      # n/2
    mov %r13, %rsi      # tw
    mov %r14, %rdx      # x
    mov %rbx, %rcx      # temporary storage for even
    
    # Recursively process even-indexed elements
    # This would require extracting even elements - for now use direct DFT
    
    jmp .fft_dft        # Fall back to direct DFT computation
    
.fft_base_case:
    # n == 1: y[0] = x[0], y[1] = x[1]
    mov (%rdx), %rax
    mov %rax, (%rcx)
    mov 8(%rdx), %rax
    mov %rax, 8(%rcx)
    jmp .fft_done
    
.fft_dft:
    # Direct DFT computation for general case
    xor %r8, %r8        # k = 0
    
.dft_k_loop:
    cmp %r12, %r8
    jge .fft_done
    
    # Compute y[k]
    xorpd %xmm0, %xmm0  # real accumulator
    xorpd %xmm1, %xmm1  # imag accumulator
    
    xor %r9, %r9        # j = 0
    
.dft_j_loop:
    cmp %r12, %r9
    jge .dft_k_next
    
    # Get x[j] = x[2*j] + i*x[2*j+1]
    mov %r9, %rax
    shl $1, %rax
    movsd (%r14,%rax,8), %xmm2  # x_real
    movsd 8(%r14,%rax,8), %xmm3 # x_imag
    
    # Compute m = (j*k) mod n
    mov %r8, %rax
    imul %r9, %rax
    xor %rdx, %rdx
    mov %r12, %rcx
    div %rcx            # rdx = (j*k) mod n
    
    # Get w(m) = tw[m] or -tw[m-n/2]
    mov %r12, %rax
    shr $1, %rax        # n/2
    
    cmp %rax, %rdx
    jl .get_tw_first_half
    
    # m >= n/2: use -tw[m - n/2]
    sub %rax, %rdx
    mov %rdx, %rax
    shl $1, %rax
    movsd (%r13,%rax,8), %xmm4  # tw_real
    movsd 8(%r13,%rax,8), %xmm5 # tw_imag
    xorpd %xmm6, %xmm6
    subsd %xmm4, %xmm6
    movapd %xmm6, %xmm4         # negate real part
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    movapd %xmm6, %xmm5         # negate imag part
    jmp .do_multiply
    
.get_tw_first_half:
    mov %rdx, %rax
    shl $1, %rax
    movsd (%r13,%rax,8), %xmm4  # tw_real
    movsd 8(%r13,%rax,8), %xmm5 # tw_imag
    
.do_multiply:
    # Multiply (x_real + i*x_imag) * (tw_real + i*tw_imag)
    # = x_real*tw_real - x_imag*tw_imag + i*(x_real*tw_imag + x_imag*tw_real)
    
    movapd %xmm2, %xmm6
    mulsd %xmm4, %xmm6  # x_real * tw_real
    movapd %xmm3, %xmm7
    mulsd %xmm5, %xmm7  # x_imag * tw_imag
    subsd %xmm7, %xmm6  # real product
    
    movapd %xmm2, %xmm7
    mulsd %xmm5, %xmm7  # x_real * tw_imag
    movapd %xmm3, %xmm8
    mulsd %xmm4, %xmm8  # x_imag * tw_real
    addsd %xmm8, %xmm7  # imag product
    
    addsd %xmm6, %xmm0  # accumulate real
    addsd %xmm7, %xmm1  # accumulate imag
    
    inc %r9
    jmp .dft_j_loop
    
.dft_k_next:
    # Store y[k]
    mov %r8, %rax
    shl $1, %rax
    movsd %xmm0, (%r15,%rax,8)
    movsd %xmm1, 8(%r15,%rax,8)
    
    inc %r8
    jmp .dft_k_loop
    
.fft_done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
