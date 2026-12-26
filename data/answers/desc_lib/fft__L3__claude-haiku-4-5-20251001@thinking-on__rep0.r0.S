.globl fft

.text

fft:
    # Arguments: rdi=n, rsi=tw, rdx=x, rcx=y
    
    # Base case: n == 1
    cmp $1, %rdi
    jne .fft_recursive
    
    # n == 1: y[0] = x[0], y[1] = x[1]
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret

.fft_recursive:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = tw
    mov %rdx, %r14        # r14 = x
    mov %rcx, %r15        # r15 = y
    
    # Calculate n/2
    mov %r12, %rax
    shr $1, %rax
    mov %rax, -8(%rbp)    # n/2
    
    # Allocate space for even and odd outputs
    # even output at -8(%rbp) - 16*n/2 = rsp-16
    # odd output at rsp - 16*n/2 - 16*n/2 = rsp-32
    mov %rax, %r9
    shl $4, %r9           # r9 = (n/2) * 16
    
    # Calculate addresses
    lea -16(%rsp), %r10   # r10 = even output address
    sub %r9, %rsp
    mov %rsp, %r11        # r11 = odd output address
    
    # Process even-indexed elements
    xor %rcx, %rcx        # counter
.even_loop:
    cmp %rax, %rcx
    jge .even_done
    
    # Copy x[2*rcx] to temp storage at r10 + rcx*16
    mov %rcx, %rbx
    shl $5, %rbx          # rbx = rcx * 32 (stride of 2)
    
    movsd (%r14,%rbx), %xmm0
    movsd 8(%r14,%rbx), %xmm1
    
    mov %rcx, %rbx
    shl $4, %rbx
    movsd %xmm0, (%r10,%rbx)
    movsd %xmm1, 8(%r10,%rbx)
    
    inc %rcx
    jmp .even_loop
    
.even_done:
    # Process odd-indexed elements
    xor %rcx, %rcx
.odd_loop:
    cmp %rax, %rcx
    jge .odd_done
    
    mov %rcx, %rbx
    shl $5, %rbx
    add $16, %rbx         # offset by 16 for odd indices
    
    movsd (%r14,%rbx), %xmm0
    movsd 8(%r14,%rbx), %xmm1
    
    mov %rcx, %rbx
    shl $4, %rbx
    movsd %xmm0, (%r11,%rbx)
    movsd %xmm1, 8(%r11,%rbx)
    
    inc %rcx
    jmp .odd_loop
    
.odd_done:
    # Calculate twiddle factor stride
    mov %r12, %r8
    shr $1, %r8           # r8 = n/2
    
    # Recursive FFT calls are simulated via jump table
    mov -8(%rbp), %rdi    # n/2
    mov %r13, %rsi        # tw
    mov %r10, %rdx        # even input
    mov -16(%rsp), %rcx   # even output (adjusted)
    
    push %r10
    push %r11
    push %r8
    push %r12
    push %r14
    push %r15
    
    # Manual recursion by jumping back to start
    jmp fft
    
.combine:
    pop %r15
    pop %r14
    pop %r12
    pop %r8
    pop %r11
    pop %r10
    
    # Now process odd part
    mov -8(%rbp), %rdi
    mov %r13, %rsi
    mov %r11, %rdx
    mov -32(%rsp), %rcx
    
    push %r10
    push %r11
    push %r8
    push %r12
    push %r14
    push %r15
    
    jmp fft
    
.combine_odd:
    pop %r15
    pop %r14
    pop %r12
    pop %r8
    pop %r11
    pop %r10
    
    # Combine even and odd results
    xor %rcx, %rcx
.combine_loop:
    cmp %r12, %rcx
    jge .combine_done
    
    mov %rcx, %rax
    and %r8, %rax
    
    # Get twiddle factor: tw[k * stride]
    mov %rcx, %rbx
    mov %r8, %rdx
    xor %edx, %edx
    mov %r8, %rax
    
    # k = rcx % (n/2)
    mov %rcx, %rax
    mov -8(%rbp), %rbx
    xor %edx, %edx
    div %rbx              # rax = rcx / (n/2), edx = rcx % (n/2)
    
    mov %edx, %rax        # rax = k
    
    # twiddle factor at tw[k * stride] where stride = n/2^(stage+1)
    # For first combine: stride = 1, so tw[k]
    mov %rax, %rbx
    shl $4, %rbx
    
    movsd (%r13,%rbx), %xmm2      # tw.real
    movsd 8(%r13,%rbx), %xmm3     # tw.imag
    
    # even_result = even[k]
    mov %rax, %rbx
    shl $4, %rbx
    movsd (%r10,%rbx), %xmm4
    movsd 8(%r10,%rbx), %xmm5
    
    # odd_result = odd[k]
    movsd (%r11,%rbx), %xmm6
    movsd 8(%r11,%rbx), %xmm7
    
    # temp = twiddle * odd_result
    # Complex multiplication: (a+bi)(c+di) = ac-bd + (ad+bc)i
    movsd %xmm2, %xmm0
    mulsd %xmm6, %xmm0   # ac
    movsd %xmm3, %xmm1
    mulsd %xmm7, %xmm1   # bd
    subsd %xmm1, %xmm0   # ac - bd (real part)
    
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8   # ad
    movsd %xmm3, %xmm9
    mulsd %xmm6, %xmm9   # bc
    addsd %xmm9, %xmm8   # ad + bc (imag part)
    
    # y[rcx] = even[k] + temp
    mov %rcx, %rbx
    shl $4, %rbx
    addsd %xmm0, %xmm4
    addsd %xmm8, %xmm5
    movsd %xmm4, (%r15,%rbx)
    movsd %xmm5, 8(%r15,%rbx)
    
    # y[rcx + n/2] = even[k] - temp
    mov %rcx, %rbx
    add -8(%rbp), %rbx
    shl $4, %rbx
    subsd %xmm0, %xmm4
    subsd %xmm8, %xmm5
    movsd %xmm4, (%r15,%rbx)
    movsd %xmm5, 8(%r15,%rbx)
    
    inc %rcx
    jmp .combine_loop
    
.combine_done:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
