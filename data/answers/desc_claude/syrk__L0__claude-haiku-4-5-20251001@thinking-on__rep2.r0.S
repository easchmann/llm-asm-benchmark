.globl syrk
syrk:
    # rdi: n
    # rsi: m
    # xmm0: alpha
    # xmm1: beta
    # rdx: C
    # rcx: A
    
    cmp $0, %rdi
    jle .Lend
    
    xor %rax, %rax      # i = 0
    
.Louter:
    cmp %rdi, %rax
    jge .Lend           # if i >= n, exit
    
    # Phase 1: Beta scaling - multiply C[i*n + j] by beta for j = 0 to i
    xor %r8, %r8        # j = 0
    
.Lbeta_loop:
    cmp %rax, %r8
    jg .Lbeta_done      # if j > i, exit beta loop
    
    # Calculate offset: (i*n + j)*8
    mov %rax, %r9
    imul %rdi, %r9      # r9 = i*n
    add %r8, %r9        # r9 = i*n + j
    shl $3, %r9         # r9 = (i*n + j)*8
    
    movsd (%rdx, %r9), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rdx, %r9)
    
    inc %r8
    jmp .Lbeta_loop
    
.Lbeta_done:
    # Phase 2: Rank-k update
    xor %r9, %r9        # k = 0
    
.Lk_loop:
    cmp %rsi, %r9
    jge .Lk_done        # if k >= m, exit k loop
    
    # Load A[i*m + k] and multiply by alpha
    mov %rax, %r10
    imul %rsi, %r10     # r10 = i*m
    add %r9, %r10       # r10 = i*m + k
    shl $3, %r10        # r10 = (i*m + k)*8
    movsd (%rcx, %r10), %xmm2
    mulsd %xmm0, %xmm2  # xmm2 = alpha * A[i*m + k]
    
    # Inner j loop: j = 0 to i
    xor %r8, %r8        # j = 0
    
.Lj_loop:
    cmp %rax, %r8
    jg .Lj_done         # if j > i, exit j loop
    
    # Load A[j*m + k]
    mov %r8, %r10
    imul %rsi, %r10     # r10 = j*m
    add %r9, %r10       # r10 = j*m + k
    shl $3, %r10        # r10 = (j*m + k)*8
    movsd (%rcx, %r10), %xmm3
    
    # Calculate offset for C[i*n + j]
    mov %rax, %r11
    imul %rdi, %r11     # r11 = i*n
    add %r8, %r11       # r11 = i*n + j
    shl $3, %r11        # r11 = (i*n + j)*8
    
    # C[i*n + j] += alpha * A[i*m + k] * A[j*m + k]
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    addsd (%rdx, %r11), %xmm4
    movsd %xmm4, (%rdx, %r11)
    
    inc %r8
    jmp .Lj_loop
    
.Lj_done:
    inc %r9
    jmp .Lk_loop
    
.Lk_done:
    inc %rax
    jmp .Louter
    
.Lend:
    ret
