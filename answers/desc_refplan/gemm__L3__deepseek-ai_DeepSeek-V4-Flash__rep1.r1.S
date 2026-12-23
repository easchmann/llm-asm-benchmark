.globl gemm
.text

gemm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save alpha and beta
    vmovapd %xmm0, %xmm8   # alpha
    vmovapd %xmm1, %xmm9   # beta
    
    # rbx = nj & ~3  (vector count for 4 doubles each)
    movq %rsi, %rbx
    andq $-4, %rbx
    
    # Save original B pointer
    movq %r9, %r10
    
    # rdi = ni (row count)
    # rsi = nj (column count)  
    # rdx = nk (k count)
    # rcx = C pointer
    # r8 = A pointer
    # r9 = B pointer
    
    # Main row loop
.Lrow_loop:
    # Test if we have any rows left
    testq %rdi, %rdi
    jz .Ldone
    
    # Save current C and A pointers for this row
    movq %rcx, %r11
    movq %r8, %r12
    
    # Scale C row by beta
    movq %rsi, %rax        # j = nj (go backwards)
    
    # Vector part for scaling
    movq %rbx, %rax        # start at vector count
    testq %rbx, %rbx
    jz .Lscalar_scale_init
    
    # Scale vector part
    xorl %eax, %eax        # j = 0
.Lvec_scale:
    cmpq %rbx, %rax
    jge .Lscalar_scale_init
    
    vmovapd (%r11,%rax,8), %ymm1
    vmulpd %ymm9, %ymm1, %ymm1
    vmovapd %ymm1, (%r11,%rax,8)
    addq $4, %rax
    jmp .Lvec_scale
    
.Lscalar_scale_init:
    # Scale scalar part
    movq %rax, %rcx        # use rcx as temp counter
.Lscalar_scale:
    cmpq %rsi, %rcx
    jge .Lk_loop_start
    
    movsd (%r11,%rcx,8), %xmm1
    mulsd %xmm9, %xmm1
    movsd %xmm1, (%r11,%rcx,8)
    incq %rcx
    jmp .Lscalar_scale
    
.Lk_loop_start:
    # k loop
    movq %r9, %r10         # B pointer for current k
    xorl %r13d, %r13d      # k = 0
    
.Lk_loop:
    cmpq %rdx, %r13
    jge .Lrow_done
    
    # s = alpha * A[i][k]
    movsd (%r12,%r13,8), %xmm0
    mulsd %xmm8, %xmm0
    vbroadcastsd %xmm0, %ymm2
    
    # Column loop - vector part
    xorl %eax, %eax        # j = 0
    cmpq %rbx, %rax
    jge .Lk_scalar_start
    
.Lk_vec:
    vmovapd (%r10,%rax,8), %ymm1
    vmulpd %ymm2, %ymm1, %ymm1
    vmovapd (%r11,%rax,8), %ymm3
    vaddpd %ymm1, %ymm3, %ymm3
    vmovapd %ymm3, (%r11,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lk_vec
    
.Lk_scalar_start:
    # Column loop - scalar part
    movq %rax, %rcx        # use rcx as temp counter
.Lk_scalar:
    cmpq %rsi, %rcx
    jge .Lk_next
    
    movsd (%r10,%rcx,8), %xmm1
    mulsd %xmm2, %xmm1
    movsd (%r11,%rcx,8), %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, (%r11,%rcx,8)
    incq %rcx
    jmp .Lk_scalar
    
.Lk_next:
    # Advance B pointer by 8*nj
    leaq (%r10,%rsi,8), %r10
    incq %r13
    jmp .Lk_loop
    
.Lrow_done:
    # Next row
    leaq (%r11,%rsi,8), %rcx  # C += 8*nj
    leaq (%r12,%rdx,8), %r8   # A += 8*nk
    decq %rdi
    jmp .Lrow_loop
    
.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
