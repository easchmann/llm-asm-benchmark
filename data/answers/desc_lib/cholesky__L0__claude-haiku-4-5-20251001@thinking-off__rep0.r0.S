.globl cholesky

cholesky:
    # rdi = n
    # rsi = A (pointer to matrix)
    
    # Preserve callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Initialize registers
    xor %r8, %r8        # j = 0
    
    cmp $0, %rdi
    jle .Lreturn_zero
    
.Lj_loop:
    # Check if j < n
    cmp %r8, %rdi
    jle .Lreturn_zero
    
    # Calculate d = A[j*n + j]
    mov %r8, %rax
    imul %rdi, %rax     # rax = j*n
    add %r8, %rax       # rax = j*n + j
    
    movsd (%rsi,%rax,8), %xmm0  # d in xmm0
    
    # Inner loop k: for (k = 0; k < j; k++)
    xor %r9, %r9        # k = 0
    
    cmp $0, %r8
    je .Lk_loop_done
    
.Lk_loop:
    cmp %r8, %r9
    jge .Lk_loop_done
    
    # d -= A[j*n + k] * A[j*n + k]
    mov %r8, %rax
    imul %rdi, %rax     # rax = j*n
    add %r9, %rax       # rax = j*n + k
    
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    
    inc %r9
    jmp .Lk_loop
    
.Lk_loop_done:
    # Check if d > 0.0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .Lreturn_error
    
    # d = sqrt(d)
    sqrtsd %xmm0, %xmm0
    
    # A[j*n + j] = d
    mov %r8, %rax
    imul %rdi, %rax
    add %r8, %rax
    movsd %xmm0, (%rsi,%rax,8)
    
    # Save d for later use
    movsd %xmm0, %xmm15    # xmm15 = d
    
    # Inner loop i: for (i = j+1; i < n; i++)
    mov %r8, %r10
    inc %r10            # i = j+1
    
.Li_loop:
    cmp %rdi, %r10
    jge .Lj_loop_end
    
    # s = A[i*n + j]
    mov %r10, %rax
    imul %rdi, %rax     # rax = i*n
    add %r8, %rax       # rax = i*n + j
    movsd (%rsi,%rax,8), %xmm2  # s in xmm2
    
    # Inner loop k: for (k = 0; k < j; k++)
    xor %r11, %r11      # k = 0
    
    cmp $0, %r8
    je .Lk2_loop_done
    
.Lk2_loop:
    cmp %r8, %r11
    jge .Lk2_loop_done
    
    # s -= A[i*n + k] * A[j*n + k]
    mov %r10, %rax
    imul %rdi, %rax
    add %r11, %rax      # rax = i*n + k
    movsd (%rsi,%rax,8), %xmm3
    
    mov %r8, %rax
    imul %rdi, %rax
    add %r11, %rax      # rax = j*n + k
    movsd (%rsi,%rax,8), %xmm4
    
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    
    inc %r11
    jmp .Lk2_loop
    
.Lk2_loop_done:
    # A[i*n + j] = s / d
    divsd %xmm15, %xmm2
    
    mov %r10, %rax
    imul %rdi, %rax
    add %r8, %rax
    movsd %xmm2, (%rsi,%rax,8)
    
    inc %r10
    jmp .Li_loop
    
.Lj_loop_end:
    inc %r8
    jmp .Lj_loop
    
.Lreturn_zero:
    xor %eax, %eax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    
.Lreturn_error:
    mov %r8, %rax
    inc %rax             # return j+1
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
