.globl fft

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n
# rsi = tw
# rdx = x
# rcx = y

fft:
    cmp $1, %rdi
    je .L_base_case
    
    # Recursive case: n > 1
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12    # r12 = n
    mov %rsi, %r13    # r13 = tw
    mov %rdx, %r14    # r14 = x
    mov %rcx, %r15    # r15 = y
    
    # Allocate 4 temporary arrays: even_x, odd_x, even_y, odd_y
    # Each array has n complex numbers = 2*n doubles = 16*n bytes
    mov %r12, %rax
    shl $4, %rax      # rax = 16*n (size of one array)
    
    mov %rax, %r8
    shl $2, %r8       # r8 = 64*n (size of 4 arrays)
    
    # Align stack to 16 bytes before allocation
    # Current stack offset from entry: 48 bytes (6 pushes)
    # After another push would be 56 bytes (which is 16-byte aligned)
    # So we need to allocate: (64*n + 8) and that keeps us aligned
    sub $8, %rsp
    sub %r8, %rsp
    
    # Set up pointers to allocated arrays
    mov %rsp, %rbx    # rbx = even_x
    lea (%rbx,%rax), %r9      # r9 = odd_x
    lea (%r9,%rax), %r10      # r10 = even_y
    lea (%r10,%rax), %r11     # r11 = odd_y
    
    # Split x into even and odd indexed elements
    # even_x[i] = x[2*i], odd_x[i] = x[2*i+1]
    xor %rcx, %rcx    # rcx = i
    
.L_split_loop:
    cmp %r12, %rcx
    jge .L_split_done
    
    mov %rcx, %rax
    shl $4, %rax      # rax = 16*i (byte offset for 2 complex numbers)
    
    # Copy x[2*i] to even_x[i]
    movsd (%r14,%rax), %xmm0
    movsd %xmm0, (%rbx,%rcx,8)
    
    movsd 8(%r14,%rax), %xmm0
    movsd %xmm0, 8(%rbx,%rcx,8)
    
    # Copy x[2*i+1] to odd_x[i]
    movsd 16(%r14,%rax), %xmm0
    movsd %xmm0, (%r9,%rcx,8)
    
    movsd 24(%r14,%rax), %xmm0
    movsd %xmm0, 8(%r9,%rcx,8)
    
    inc %rcx
    jmp .L_split_loop
    
.L_split_done:
    # Recursive call: fft(n/2, tw, even_x, even_y)
    mov %r12, %rdi
    shr $1, %rdi      # rdi = n/2
    mov %r13, %rsi    # rsi = tw
    mov %rbx, %rdx    # rdx = even_x
    mov %r10, %rcx    # rcx = even_y
    call fft
    
    # Recursive call: fft(n/2, tw, odd_x, odd_y)
    mov %r12, %rdi
    shr $1, %rdi      # rdi = n/2
    mov %r13, %rsi    # rsi = tw
    mov %r9, %rdx     # rdx = odd_x
    mov %r11, %rcx    # rcx = odd_y
    call fft
    
    # Combine results
    mov %r12, %rax
    shr $1, %rax      # rax = n/2
    
    xor %rcx, %rcx    # rcx = k
    
.L_combine_loop:
    cmp %rax, %rcx
    jge .L_combine_done
    
    # Calculate byte offsets
    mov %rcx, %rdx
    shl $4, %rdx      # rdx = 16*k
    
    # Load even_y[k]
    movsd (%r10,%rdx), %xmm0  # even_y_real
    movsd 8(%r10,%rdx), %xmm1 # even_y_imag
    
    # Load odd_y[k]
    movsd (%r11,%rdx), %xmm2  # odd_y_real
    movsd 8(%r11,%rdx), %xmm3 # odd_y_imag
    
    # Load tw[k]
    movsd (%r13,%rdx), %xmm4  # tw_real
    movsd 8(%r13,%rdx), %xmm5 # tw_imag
    
    # Compute tw[k] * odd_y[k] = (a+bi)(c+di) = (ac-bd) + (ad+bc)i
    movsd %xmm4, %xmm6
    mulsd %xmm2, %xmm6        # ac
    movsd %xmm5, %xmm7
    mulsd %xmm3, %xmm7        # bd
    subsd %xmm7, %xmm6        # ac - bd (real part)
    
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7        # ad
    movsd %xmm5, %xmm8
    mulsd %xmm2, %xmm8        # bc
    addsd %xmm8, %xmm7        # ad + bc (imag part)
    
    # y[k] = even_y[k] + tw[k] * odd_y[k]
    movsd %xmm0, %xmm2
    addsd %xmm6, %xmm2
    movsd %xmm2, (%r15,%rdx)
    
    movsd %xmm1, %xmm2
    addsd %xmm7, %xmm2
    movsd %xmm2, 8(%r15,%rdx)
    
    # y[k + n/2] = even_y[k] - tw[k] * odd_y[k]
    mov %rcx, %rbx
    add %rax, %rbx    # rbx = k + n/2
    mov %rbx, %r8
    shl $4, %r8       # r8 = 16*(k + n/2)
    
    movsd %xmm0, %xmm2
    subsd %xmm6, %xmm2
    movsd %xmm2, (%r15,%r8)
    
    movsd %xmm1, %xmm2
    subsd %xmm7, %xmm2
    movsd %xmm2, 8(%r15,%r8)
    
    inc %rcx
    jmp .L_combine_loop
    
.L_combine_done:
    add %r8, %rsp
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.L_base_case:
    # n == 1: y[0] = x[0]
    movsd (%rdx), %xmm0
    movsd %xmm0, (%rcx)
    movsd 8(%rdx), %xmm0
    movsd %xmm0, 8(%rcx)
    ret
