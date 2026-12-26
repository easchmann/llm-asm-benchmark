.globl bicg
bicg:
    # Arguments:
    # %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p
    # 8(%rsp) = r
    
    mov 8(%rsp), %rax       # %rax = r
    
    # Initialize s to 0
    xor %r10, %r10
    test %rdi, %rdi
    jz main_loop
    
    # Initialize with AVX where possible
    mov %rdi, %r13
    shr $2, %r13            # %r13 = m / 4
    
    test %r13, %r13
    jz init_scalar
    
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r14, %r14
    
init_avx:
    cmp %r14, %r13
    jge init_scalar_start
    
    vmovupd %ymm0, (%rcx, %r14, 32)
    inc %r14
    jmp init_avx
    
init_scalar_start:
    mov %r14, %r10
    shl $2, %r10            # %r10 = (%r14) * 4
    
init_scalar:
    cmp %r10, %rdi
    jge main_loop
    
init_scalar_loop:
    movq $0, (%rcx, %r10, 8)
    inc %r10
    jmp init_scalar_loop
    
main_loop:
    xor %r11, %r11          # %r11 = i
    test %rsi, %rsi
    jz done
    
i_loop:
    cmp %r11, %rsi
    jge done
    
    # Compute i*m
    mov %r11, %r12
    imul %rdi, %r12
    
    # Compute q[i] = sum of A[i*m+j] * p[j]
    xorpd %xmm0, %xmm0
    xor %r10, %r10
    
    test %rdi, %rdi
    jz store_q
    
q_loop:
    cmp %r10, %rdi
    jge store_q
    
    mov %r12, %r13
    add %r10, %r13
    
    movsd (%rdx, %r13, 8), %xmm1
    movsd (%r9, %r10, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r10
    jmp q_loop
    
store_q:
    movsd %xmm0, (%r8, %r11, 8)
    
    # Update s[j] += r[i] * A[i*m+j]
    movsd (%rax, %r11, 8), %xmm0
    xor %r10, %r10
    
    test %rdi, %rdi
    jz next_i
    
s_loop:
    cmp %r10, %rdi
    jge next_i
    
    mov %r12, %r13
    add %r10, %r13
    
    movsd (%rdx, %r13, 8), %xmm1
    mulsd %xmm0, %xmm1
    
    movsd (%rcx, %r10, 8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx, %r10, 8)
    
    inc %r10
    jmp s_loop
    
next_i:
    inc %r11
    jmp i_loop
    
done:
    ret
