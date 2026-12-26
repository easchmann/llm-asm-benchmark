.globl fft

fft:
    # rdi = n
    # rsi = tw (twiddle factors: n elements, or empty if n=1)
    # rdx = x (input: 2*n doubles)
    # rcx = y (output: 2*n doubles)
    
    cmp $1, %rdi
    jne .Lrecursive
    
    # Base case: n == 1
    # y = x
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
    
    # n/2
    mov %r12, %r8
    shr $1, %r8         # r8 = n/2
    
    # Allocate buffers: need ~5*n doubles = 40*n bytes
    mov %r8, %r9
    shl $4, %r9         # r9 = 16*n (bytes for n complex = n doubles)
    mov %r9, %r10
    imul $3, %r10       # r10 = 48*n bytes
    sub %r10, %rsp
    and $-16, %rsp
    
    mov %rsp, %r10      # r10 = even_x buffer
    lea (%r10, %r9), %r11  # r11 = odd_x buffer
    mov %r8, %rax
    shr $1, %rax        # rax = n/4
    shl $4, %rax        # rax = 16*n/4 = 4*n (tw_half size in bytes)
    lea (%r11, %r9), %rbx  # rbx = tw_half buffer
    lea (%rbx, %rax), %rcx  # rcx = even_y buffer
    lea (%rcx, %r9), %rdx   # rdx = odd_y buffer
    
    # Extract even elements: x[0,2,4,...] -> even_x
    xor %rax, %rax
.Le:    cmp %r8, %rax
    jge .Le_done
    mov %rax, %r10
    shl $2, %r10        # 4*rax = index to complex element 2*rax in x (in doubles)
    movapd (%r14, %r10, 8), %xmm0
    mov %rax, %r10
    shl $1, %r10        # 2*rax
    movapd %xmm0, (%rsp, %r10, 8)
    inc %rax
    jmp .Le
.Le_done:
    
    # Extract odd elements: x[1,3,5,...] -> odd_x
    xor %rax, %rax
.Lo:    cmp %r8, %rax
    jge .Lo_done
    mov %rax, %r10
    shl $2, %r10
    add $1, %r10        # 4*rax+1
    movapd (%r14, %r10, 8), %xmm0
    mov %rax, %r10
    shl $1, %r10
    movapd %xmm0, (%r11, %r10, 8)
    inc %rax
    jmp .Lo
.Lo_done:
    
    # Extract tw: tw[0,2,4,...] -> tw_half
    mov %r8, %r10
    shr $1, %r10        # n/4
    xor %rax, %rax
.Lt:    cmp %r10, %rax
    jge .Lt_done
    mov %rax, %r11
    shl $1, %r11        # 2*rax
    movapd (%r13, %r11, 8), %xmm0
    movapd %xmm0, (%rbx, %rax, 16)
    inc %rax
    jmp .Lt
.Lt_done:
    
    # Save rcx, rdx to stack temporarily
    mov %rcx, -8(%rbp)   # even_y
    mov %rdx, -16(%rbp)  # odd_y
    
    # FFT(n/2, tw_half, even_x, even_y)
    mov %r8, %rdi
    mov %rbx, %rsi
    mov %rsp, %rdx
    mov %rcx, %rcx
    call fft
    
    # FFT(n/2, tw_half, odd_x, odd_y)
    mov %r8, %rdi
    mov %rbx, %rsi
    mov %r11, %rdx
    mov -16(%rbp), %rcx
    call fft
    
    # Combine: y[k] = even[k] + tw[k]*odd[k], y[k+n/2] = even[k] - tw[k]*odd[k]
    mov -8(%rbp), %r10
    mov -16(%rbp), %r11
    xor %rax, %rax
.Lcomb:  cmp %r8, %rax
    jge .Lcomb_done
    
    mov %rax, %r9
    shl $1, %r9
    
    # Load even[k], odd[k], tw[k]
    movapd (%r10, %r9, 8), %xmm0   # even_y[k]
    movapd (%r11, %r9, 8), %xmm1   # odd_y[k]
    movapd (%r13, %r9, 8), %xmm2   # tw[k] = {r, i}
    
    # Complex multiply: xmm1 = odd * tw
    movapd %xmm1, %xmm3
    movapd %xmm2, %xmm4
    unpcklpd %xmm3, %xmm3          # {odd_r, odd_r}
    unpckhpd %xmm1, %xmm1          # {odd_i, odd_i}
    mulpd %xmm4, %xmm3             # {odd_r*tw_r, odd_r*tw_i}
    movapd %xmm2, %xmm4
    shufpd $1, %xmm4, %xmm4        # {tw_i, tw_r}
    xorpd %xmm5, %xmm5
    subsd %xmm5, %xmm5             # xmm5 = {0, 0}
    movsd $-0.0, %xmm5
    unpckhpd %xmm5, %xmm5          # {-0, -0}
    xorpd %xmm5, %xmm4             # {-tw_i, tw_r}
    mulpd %xmm4, %xmm1             # {-odd_i*tw_i, odd_i*tw_r}
    addpd %xmm1, %xmm3             # xmm3 = result of odd*tw
    
    # y[k] = even + tmp
    movapd %xmm0, %xmm4
    addpd %xmm3, %xmm4
    mov %rax, %r9
    shl $1, %r9
    movapd %xmm4, (%r15, %r9, 8)
    
    # y[k + n/2] = even - tmp
    movapd %xmm0, %xmm4
    subpd %xmm3, %xmm4
    mov %rax, %r9
    add %r8, %r9
    shl $1, %r9
    movapd %xmm4, (%r15, %r9, 8)
    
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
