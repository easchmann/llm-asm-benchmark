.globl fft

fft:
    cmp $1, %rdi
    je .Lbase_case
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          // n
    mov %rsi, %r13          // tw
    mov %rdx, %r14          // x
    mov %rcx, %r15          // y
    
    // Calculate n/2
    mov %r12, %r10
    shr %r10                // r10 = n/2
    
    // Calculate allocation size: n * 8 bytes
    mov %r10, %rax
    lea (%rax, %rax), %rax  // rax = 2*(n/2) = n
    shl $3, %rax            // rax = n * 8 bytes
    
    // Allocate: even_data, odd_data, tw_next
    sub $24, %rsp           // Alignment
    sub %rax, %rsp
    mov %rsp, %rbx          // rbx = even_data
    
    sub %rax, %rsp
    mov %rsp, %r8           // r8 = odd_data
    
    sub %rax, %rsp
    mov %rsp, %r9           // r9 = tw_next
    
    // Copy even-indexed complex numbers (x_0, x_2, x_4, ...)
    xor %rcx, %rcx
.Lcopy_even:
    cmp %r10, %rcx
    jge .Lcopy_even_done
    
    mov %rcx, %r11
    shl $5, %r11            // r11 = rcx * 32 (offset to x[2*rcx])
    mov 0(%r14, %r11), %rax
    mov 8(%r14, %r11), %rdx
    
    mov %rcx, %r11
    shl $4, %r11            // r11 = rcx * 16
    mov %rax, 0(%rbx, %r11)
    mov %rdx, 8(%rbx, %r11)
    
    inc %rcx
    jmp .Lcopy_even
.Lcopy_even_done:
    
    // Copy odd-indexed complex numbers (x_1, x_3, x_5, ...)
    xor %rcx, %rcx
.Lcopy_odd:
    cmp %r10, %rcx
    jge .Lcopy_odd_done
    
    mov %rcx, %r11
    shl $5, %r11            // r11 = rcx * 32
    mov 16(%r14, %r11), %rax
    mov 24(%r14, %r11), %rdx
    
    mov %rcx, %r11
    shl $4, %r11
    mov %rax, 0(%r8, %r11)
    mov %rdx, 8(%r8, %r11)
    
    inc %rcx
    jmp .Lcopy_odd
.Lcopy_odd_done:
    
    // Prepare tw_next: every other element of tw
    mov %r10, %r11
    shr %r11                // r11 = n/4
    
    cmp $0, %r11
    je .Lno_tw_next
    
    xor %rcx, %rcx
.Lcopy_tw:
    cmp %r11, %rcx
    jge .Lcopy_tw_done
    
    mov %rcx, %r11
    shl $5, %r11            // r11 = rcx * 32
    mov 0(%r13, %r11), %rax
    mov 8(%r13, %r11), %rdx
    
    mov %rcx, %r11
    shl $4, %r11
    mov %rax, 0(%r9, %r11)
    mov %rdx, 8(%r9, %r11)
    
    inc %rcx
    jmp .Lcopy_tw
.Lcopy_tw_done:
    
.Lno_tw_next:
    // Recursive calls
    mov %r10, %rdi
    mov %r9, %rsi
    mov %rbx, %rdx
    mov %r15, %rcx
    call fft
    
    mov %r10, %rdi
    mov %r9, %rsi
    mov %r8, %rdx
    mov %r15, %rcx
    mov %r10, %rax
    shl $4, %rax            // rax = (n/2) * 16 = n * 8
    add %rax, %rcx          // rcx = y + n*8
    call fft
    
    // Combine: y[k] = even[k] + tw[k]*odd[k], y[n/2+k] = even[k] - tw[k]*odd[k]
    xor %rcx, %rcx
.Lcombine:
    cmp %r10, %rcx
    jge .Lcombine_done
    
    mov %rcx, %r11
    shl $4, %r11            // r11 = rcx * 16
    
    // Load even_fft[rcx]
    movsd 0(%r15, %r11), %xmm0
    movsd 8(%r15, %r11), %xmm1
    
    // Calculate offset to odd_fft array
    mov %r10, %rax
    shl $4, %rax            // rax = r10 * 16 = n * 8
    lea 0(%r15, %rax), %rax // rax = y + n*8
    
    // Load odd_fft[rcx]
    movsd 0(%rax, %r11), %xmm2
    movsd 8(%rax, %r11), %xmm3
    
    // Load tw[rcx]
    movsd 0(%r13, %r11), %xmm4
    movsd 8(%r13, %r11), %xmm5
    
    // Complex multiply: tw[rcx] * odd[rcx]
    movsd %xmm2, %xmm6
    movsd %xmm3, %xmm7
    
    mulsd %xmm4, %xmm6
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6      // real part
    
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm9
    
    mulsd %xmm5, %xmm7
    mulsd %xmm4, %xmm9
    addsd %xmm7, %xmm9      // imag part
    
    // y[k] = even[k] + (tw*odd)
    movsd %xmm0, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm1, %xmm8
    addsd %xmm9, %xmm8
    
    movsd %xmm7, 0(%r15, %r11)
    movsd %xmm8, 8(%r15, %r11)
    
    // y[n/2+k] = even[k] - (tw*odd)
    subsd %xmm6, %xmm0
    subsd %xmm9, %xmm1
    
    movsd %xmm0, 0(%rax, %r11)
    movsd %xmm1, 8(%rax, %r11)
    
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

.Lbase_case:
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret
