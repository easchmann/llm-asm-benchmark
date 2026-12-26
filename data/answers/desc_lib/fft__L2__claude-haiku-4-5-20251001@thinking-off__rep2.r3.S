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
    # At this point, stack is misaligned by 48 bytes (6 pushes * 8 bytes)
    # We need 16-byte alignment before calls, so we need to add padding
    sub $8, %rsp        # Align to 16 bytes (48 + 8 = 56, which is 16-byte aligned relative to entry)
    
    mov %rdi, %r12    # r12 = n
    mov %rsi, %r13    # r13 = tw
    mov %rdx, %r14    # r14 = x
    mov %rcx, %r15    # r15 = y
    
    # Compute size needed: 16*n bytes per array, 4 arrays
    mov %r12, %rax
    shl $4, %rax      # rax = 16*n
    
    # Allocate 4 * 16*n bytes on stack
    mov %rax, %r8
    shl $2, %r8       # r8 = 64*n
    sub %r8, %rsp
    
    # Set up pointers to allocated arrays
    mov %rsp, %rbx    # rbx = even_x
    add %rax, %rbx    # rbx = even_x + 16*n
    mov %rbx, %r9     # r9 = odd_x
    add %rax, %r9     # r9 = odd_x + 16*n
    mov %r9, %r10     # r10 = even_y
    add %rax, %r10    # r10 = even_y + 16*n
    mov %r10, %r11    # r11 = odd_y
    
    # Actually set pointers correctly
    mov %rsp, %rbx    # rbx = even_x
    mov %rax, %rcx
    add %rbx, %rcx
    mov %rcx, %r9     # r9 = odd_x (even_x + 16*n)
    add %rax, %rcx
    mov %rcx, %r10    # r10 = even_y (odd_x + 16*n)
    add %rax, %rcx
    mov %rcx, %r11    # r11 = odd_y (even_y + 16*n)
    
    # Split x into even and odd parts (every other element)
    xor %rcx, %rcx    # rcx = i (index from 0 to n)
    
.L_split_loop:
    cmp %r12, %rcx
    jge .L_split_done
    
    # even_x[i*2] = x[i*4], even_x[i*2+1] = x[i*4+1]
    mov %rcx, %rax
    shl $3, %rax      # rax = 8*i (byte offset for complex number)
    
    movsd (%r14,%rax), %xmm0
    movsd %xmm0, (%rbx,%rax)
    
    movsd 8(%r14,%rax), %xmm0
    movsd %xmm0, 8(%rbx,%rax)
    
    # odd_x[i*2] = x[(i+n)*4], odd_x[i*2+1] = x[(i+n)*4+1]
    mov %rcx, %rax
    add %r12, %rax    # rax = i + n
    shl $3, %rax      # rax = 8*(i+n)
    
    movsd (%r14,%rax), %xmm0
    mov %rcx, %rdx
    shl $3, %rdx      # rdx = 8*i
    movsd %xmm0, (%r9,%rdx)
    
    movsd 8(%r14,%rax), %xmm0
    movsd %xmm0, 8(%r9,%rdx)
    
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
    shr $1, %rdi
    mov %r13, %rsi
    mov %r9, %rdx
    mov %r11, %rcx
    call fft
    
    # Combine results
    mov %r12, %rax
    shr $1, %rax      # rax = n/2
    
    xor %rcx, %rcx    # rcx = k
.L_combine_loop:
    cmp %rax, %rcx
    jge .L_combine_done
    
    # Load even_y[k] = even_y[2*k] + i*even_y[2*k+1]
    mov %rcx, %rdx
    shl $3, %rdx      # rdx = 8*k
    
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
    mov %rcx, %rdx
    shl $3, %rdx
    
    movsd %xmm0, %xmm2
    addsd %xmm6, %xmm2
    movsd %xmm2, (%r15,%rdx)
    
    movsd %xmm1, %xmm2
    addsd %xmm7, %xmm2
    movsd %xmm2, 8(%r15,%rdx)
    
    # y[k + n/2] = even_y[k] - tw[k] * odd_y[k]
    mov %rcx, %rdx
    add %rax, %rdx    # rdx = k + n/2
    shl $3, %rdx
    
    movsd %xmm0, %xmm2
    subsd %xmm6, %xmm2
    movsd %xmm2, (%r15,%rdx)
    
    movsd %xmm1, %xmm2
    subsd %xmm7, %xmm2
    movsd %xmm2, 8(%r15,%rdx)
    
    inc %rcx
    jmp .L_combine_loop
    
.L_combine_done:
    add $8, %rsp       # Remove alignment padding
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
