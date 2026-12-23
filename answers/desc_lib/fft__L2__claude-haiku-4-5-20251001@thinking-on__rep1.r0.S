.globl fft

fft:
    # rdi = n, rsi = tw, rdx = x, rcx = y
    cmp $1, %rdi
    je .Lbase_case
    
    # Recursive Cooley-Tukey FFT
    push %rbp
    mov %rsp, %rbp
    sub $131072, %rsp      # Allocate 128KB for temporaries
    and $-16, %rsp         # Align to 16 bytes
    
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx
    
    mov %rdi, %r12         # r12 = n
    mov %rsi, %r13         # r13 = tw
    mov %rdx, %r14         # r14 = x
    mov %rcx, %r15         # r15 = y
    
    # Calculate n/2
    mov %r12, %rax
    shr %rax               # rax = n/2
    mov %rax, %rbx         # rbx = n/2
    
    # Set up temporary buffer addresses (8KB each)
    mov %rsp, %r8          # x_even
    add $32768, %r8, %r9   # x_odd
    add $65536, %r8, %r10  # y_even
    add $98304, %r8, %r11  # y_odd
    
    # Extract even-indexed elements: x_even[i] = x[2*i]
    xor %rcx, %rcx
.Lextract_even:
    cmp %rbx, %rcx
    jge .Lextract_even_done
    
    mov %rcx, %rax
    shl $4, %rax           # 16*i (byte offset for complex pair)
    
    movsd 0(%r14,%rax), %xmm0
    movsd 8(%r14,%rax), %xmm1
    
    mov %rcx, %rax
    shl $3, %rax           # 8*i
    movsd %xmm0, 0(%r8,%rax)
    movsd %xmm1, 8(%r8,%rax)
    
    inc %rcx
    jmp .Lextract_even

.Lextract_even_done:
    # Extract odd-indexed elements: x_odd[i] = x[2*i+1]
    xor %rcx, %rcx
.Lextract_odd:
    cmp %rbx, %rcx
    jge .Lextract_odd_done
    
    mov %rcx, %rax
    shl $4, %rax
    add $16, %rax          # 16*i + 16 (offset for x[2*i+1])
    
    movsd 0(%r14,%rax), %xmm0
    movsd 8(%r14,%rax), %xmm1
    
    mov %rcx, %rax
    shl $3, %rax
    movsd %xmm0, 0(%r9,%rax)
    movsd %xmm1, 8(%r9,%rax)
    
    inc %rcx
    jmp .Lextract_odd

.Lextract_odd_done:
    # Recursive calls: fft(n/2, tw, x_even, y_even)
    mov %rbx, %rdi
    mov %r13, %rsi
    mov %r8, %rdx
    mov %r10, %rcx
    call fft
    
    # Recursive call: fft(n/2, tw, x_odd, y_odd)
    mov %rbx, %rdi
    mov %r13, %rsi
    mov %r9, %rdx
    mov %r11, %rcx
    call fft
    
    # Combine results
    xor %rcx, %rcx
.Lcombine:
    cmp %rbx, %rcx
    jge .Lcombine_done
    
    mov %rcx, %rax
    shl $3, %rax           # 8*k
    
    # Load y_even[k]
    movsd 0(%r10,%rax), %xmm0
    movsd 8(%r10,%rax), %xmm1
    
    # Load y_odd[k]
    movsd 0(%r11,%rax), %xmm2
    movsd 8(%r11,%rax), %xmm3
    
    # Load tw[k]
    movsd 0(%r13,%rax), %xmm4
    movsd 8(%r13,%rax), %xmm5
    
    # Compute tw[k] * y_odd[k] = (a+bi)(c+di) = (ac-bd) + (ad+bc)i
    movapd %xmm4, %xmm6
    mulsd %xmm2, %xmm6    # ac
    movapd %xmm5, %xmm7
    mulsd %xmm3, %xmm7    # bd
    subsd %xmm7, %xmm6    # ac-bd (real)
    
    movapd %xmm4, %xmm7
    mulsd %xmm3, %xmm7    # ad
    movapd %xmm5, %xmm8
    mulsd %xmm2, %xmm8    # bc
    addsd %xmm8, %xmm7    # ad+bc (imag)
    
    # y[k] = y_even[k] + tw[k]*y_odd[k]
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm1
    mov %rcx, %rax
    shl $3, %rax
    movsd %xmm0, 0(%r15,%rax)
    movsd %xmm1, 8(%r15,%rax)
    
    # y[k+n/2] = y_even[k] - tw[k]*y_odd[k]
    movsd 0(%r10,%rax), %xmm0
    movsd 8(%r10,%rax), %xmm1
    subsd %xmm6, %xmm0
    subsd %xmm7, %xmm1
    mov %rcx, %rax
    add %rbx, %rax         # k + n/2
    shl $3, %rax
    movsd %xmm0, 0(%r15,%rax)
    movsd %xmm1, 8(%r15,%rax)
    
    inc %rcx
    jmp .Lcombine

.Lcombine_done:
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    mov %rbp, %rsp
    pop %rbp
    ret

.Lbase_case:
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret
