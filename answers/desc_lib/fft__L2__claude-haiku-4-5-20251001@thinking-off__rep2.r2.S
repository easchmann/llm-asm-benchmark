.globl fft

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n
# rsi = tw
# rdx = x
# rcx = y

fft:
    # Base case: n == 1
    cmp $1, %rdi
    je .L_base_case
    
    # Recursive case: n > 1
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp          # Space for 8 local variables (pointers)
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Stack layout after pushes:
    # [rbp-8]:  even_x
    # [rbp-16]: odd_x
    # [rbp-24]: even_y
    # [rbp-32]: odd_y
    # Then pushes for r15,r14,r13,r12,rbx
    
    mov %rdi, %r12    # r12 = n
    mov %rsi, %r13    # r13 = tw
    mov %rdx, %r14    # r14 = x
    mov %rcx, %r15    # r15 = y
    
    # Allocate space for even and odd subarrays
    # Each needs 2*n doubles = 16*n bytes
    mov %r12, %rax
    shl $4, %rax      # rax = 16*n
    
    # Allocate even_x
    sub %rax, %rsp
    mov %rsp, %rbx    # rbx = even_x
    mov %rbx, -8(%rbp)
    
    # Allocate odd_x
    sub %rax, %rsp
    mov %rsp, %r8     # r8 = odd_x
    mov %r8, -16(%rbp)
    
    # Allocate even_y
    sub %rax, %rsp
    mov %rsp, %r9     # r9 = even_y
    mov %r9, -24(%rbp)
    
    # Allocate odd_y
    sub %rax, %rsp
    mov %rsp, %r10    # r10 = odd_y
    mov %r10, -32(%rbp)
    
    # Split x into even and odd parts
    xor %r11, %r11    # r11 = i (index)
.L_split_loop:
    cmp %r12, %r11
    jge .L_split_done
    
    # even_x[i] = x[2*i]
    mov %r11, %rax
    shl $3, %rax      # rax = 8*i (byte offset)
    movsd (%r14,%rax), %xmm0
    movsd %xmm0, (%rbx,%rax)
    
    # even_x[i+n/2] = x[2*i+1]
    movsd 8(%r14,%rax), %xmm0
    movsd %xmm0, 8(%rbx,%rax)
    
    # odd_x[i] = x[2*(i+n)]
    mov %r11, %rax
    add %r12, %rax    # rax = i + n
    shl $3, %rax      # rax = 8*(i+n) (byte offset)
    
    movsd (%r14,%rax), %xmm0
    mov %r11, %rcx
    shl $3, %rcx
    movsd %xmm0, (%r8,%rcx)
    
    movsd 8(%r14,%rax), %xmm0
    movsd %xmm0, 8(%r8,%rcx)
    
    inc %r11
    jmp .L_split_loop
    
.L_split_done:
    # Recursive call: fft(n/2, tw, even_x, even_y)
    mov %r12, %rax
    shr $1, %rax      # rax = n/2
    mov %rax, %rdi
    mov %r13, %rsi
    mov %rbx, %rdx
    mov %r9, %rcx
    call fft
    
    # Recursive call: fft(n/2, tw, odd_x, odd_y)
    mov %r12, %rax
    shr $1, %rax
    mov %rax, %rdi
    mov %r13, %rsi
    mov %r8, %rdx
    mov %r10, %rcx
    call fft
    
    # Combine results
    mov %r12, %rax
    shr $1, %rax      # rax = n/2
    
    xor %r11, %r11    # r11 = k
.L_combine_loop:
    cmp %rax, %r11
    jge .L_combine_done
    
    # Load even_y[k] and odd_y[k]
    mov %r11, %rcx
    shl $3, %rcx      # rcx = 8*k
    
    movsd (%r9,%rcx), %xmm0  # even_y_real
    movsd 8(%r9,%rcx), %xmm1 # even_y_imag
    movsd (%r10,%rcx), %xmm2 # odd_y_real
    movsd 8(%r10,%rcx), %xmm3 # odd_y_imag
    
    # Load tw[k]
    movsd (%r13,%rcx), %xmm4  # tw_real
    movsd 8(%r13,%rcx), %xmm5 # tw_imag
    
    # Compute tw[k] * odd_y[k]
    # (a + bi)(c + di) = (ac - bd) + (ad + bc)i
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
    mov %r11, %rcx
    shl $3, %rcx
    
    movsd %xmm0, %xmm2
    addsd %xmm6, %xmm2
    movsd %xmm2, (%r15,%rcx)  # y[k].real
    
    movsd %xmm1, %xmm2
    addsd %xmm7, %xmm2
    movsd %xmm2, 8(%r15,%rcx) # y[k].imag
    
    # y[k + n/2] = even_y[k] - tw[k] * odd_y[k]
    mov %r12, %rbx
    shr $1, %rbx
    add %r11, %rbx
    mov %rbx, %rcx
    shl $3, %rcx
    
    movsd %xmm0, %xmm2
    subsd %xmm6, %xmm2
    movsd %xmm2, (%r15,%rcx)
    
    movsd %xmm1, %xmm2
    subsd %xmm7, %xmm2
    movsd %xmm2, 8(%r15,%rcx)
    
    inc %r11
    jmp .L_combine_loop
    
.L_combine_done:
    # Cleanup stack
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
    
.L_base_case:
    # n == 1: y[0] = x[0]
    movsd (%rdx), %xmm0
    movsd %xmm0, (%rcx)
    movsd 8(%rdx), %xmm0
    movsd %xmm0, 8(%rcx)
    ret
