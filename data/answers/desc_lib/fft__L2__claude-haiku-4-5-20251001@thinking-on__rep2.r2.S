.globl fft

fft:
    # rdi = n, rsi = tw, rdx = x, rcx = y
    
    cmp $1, %rdi
    jne .Lrecursive
    
    # Base case: n == 1
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret

.Lrecursive:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13      # r13 = tw
    mov %rdx, %r14      # r14 = x
    mov %rcx, %r15      # r15 = y
    
    mov %r12, %r8
    shr $1, %r8         # r8 = n/2
    
    # Allocate: local_vars (16 bytes) + even_x (8n bytes) + odd_x (8n bytes) + tw_half (4n bytes) = 20n + 16 bytes
    mov %r8, %r9
    shl $4, %r9         # r9 = 8n bytes
    
    mov %r9, %r10
    add %r10, %r10      # r10 = 16n bytes
    
    mov %r8, %rcx
    shr $1, %rcx        # rcx = n/4
    mov %rcx, %rax
    shl $4, %rax        # rax = 4n bytes
    add %rax, %r10      # r10 = 20n bytes
    
    add $16, %r10       # r10 = 20n + 16 bytes (for local variables)
    
    sub %r10, %rsp
    and $-16, %rsp
    
    # Save output pointers in allocated space
    mov %r15, (%rsp)
    mov %r8, %rcx
    shl $1, %rcx
    lea (%r15, %rcx, 8), %rcx
    mov %rcx, 8(%rsp)
    
    # Calculate actual buffer positions
    lea 16(%rsp), %r10      # r10 = even_x
    lea (%r10, %r9), %r11   # r11 = odd_x
    mov %r8, %rcx
    shr $1, %rcx            # rcx = n/4
    mov %rcx, %rax
    shl $4, %rax            # rax = 4n bytes
    lea (%r11, %rax), %rbx  # rbx = tw_half
    
    # Extract even elements
    xor %rax, %rax
.Le:    cmp %r8, %rax
    jge .Le_done
    mov %rax, %rcx
    shl $2, %rcx
    movapd (%r14, %rcx, 8), %xmm0
    mov %rax, %rcx
    shl $1, %rcx
    movapd %xmm0, (%r10, %rcx, 8)
    inc %rax
    jmp .Le
.Le_done:
    
    # Extract odd elements
    xor %rax, %rax
.Lo:    cmp %r8, %rax
    jge .Lo_done
    mov %rax, %rcx
    shl $2, %rcx
    add $1, %rcx
    movapd (%r14, %rcx, 8), %xmm0
    mov %rax, %rcx
    shl $1, %rcx
    movapd %xmm0, (%r11, %rcx, 8)
    inc %rax
    jmp .Lo
.Lo_done:
    
    # Extract tw[0,2,4,...]
    mov %r8, %rcx
    shr $1, %rcx        # rcx = n/4
    xor %rax, %rax
.Lt:    cmp %rcx, %rax
    jge .Lt_done
    mov %rax, %rdx
    shl $5, %rdx        # rdx = 32*rax bytes
    movapd (%r13, %rdx), %xmm0
    mov %rax, %rdx
    shl $4, %rdx
    movapd %xmm0, (%rbx, %rdx)
    inc %rax
    jmp .Lt
.Lt_done:
    
    # FFT(n/2, tw_half, even_x, even_y)
    mov %r8, %rdi
    mov %rbx, %rsi
    mov %r10, %rdx
    mov %r15, %rcx
    call fft
    
    # FFT(n/2, tw_half, odd_x, odd_y)
    mov %r8, %rdi
    mov %rbx, %rsi
    mov %r11, %rdx
    mov 8(%rsp), %rcx
    call fft
    
    # Combine
    mov (%rsp), %r10
    mov 8(%rsp), %r11
    xor %rax, %rax
    
.Lcomb:  cmp %r8, %rax
    jge .Lcomb_done
    
    mov %rax, %r9
    shl $1, %r9
    
    movapd (%r10, %r9, 8), %xmm0
    movapd (%r11, %r9, 8), %xmm1
    movapd (%r13, %r9, 8), %xmm2
    
    # Complex multiply: xmm4 = odd * tw
    movapd %xmm1, %xmm4
    movapd %xmm2, %xmm5
    shufpd $0, %xmm5, %xmm5
    mulpd %xmm5, %xmm4
    
    movapd %xmm2, %xmm5
    shufpd $3, %xmm5, %xmm5
    movapd %xmm1, %xmm6
    shufpd $1, %xmm6, %xmm6
    mulpd %xmm5, %xmm6
    
    addsubpd %xmm6, %xmm4
    
    # y[k] = even + tmp
    movapd %xmm0, %xmm5
    addpd %xmm4, %xmm5
    movapd %xmm5, (%r10, %r9, 8)
    
    # y[k+n/2] = even - tmp
    movapd %xmm0, %xmm5
    subpd %xmm4, %xmm5
    mov %rax, %rcx
    add %r8, %rcx
    mov %rcx, %r9
    shl $1, %r9
    movapd %xmm5, (%r10, %r9, 8)
    
    inc %rax
    jmp .Lcomb
    
.Lcomb_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
