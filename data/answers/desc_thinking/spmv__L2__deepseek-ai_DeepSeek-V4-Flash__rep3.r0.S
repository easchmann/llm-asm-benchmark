    .text
    .globl spmv
    .type spmv, @function
spmv:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 8(%rsp) = y
    
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp           # alignment (total pushes = 48 + 8 = 56, so 8+ alignment)
    
    mov     %rdi, %r12         # r12 = nrows
    mov     %rsi, %r13         # r13 = ncols
    mov     %rdx, %r14         # r14 = rowptr
    mov     %rcx, %r15         # r15 = col
    mov     %r8, %rbx          # rbx = val
    mov     %r9, %rcx          # rcx = x
    mov     48(%rsp), %r9      # r9 = y  (after 5 pushes + sub, y is at 8+40=48)
    
    xor     %eax, %eax         # row index
    vxorpd  %ymm0, %ymm0, %ymm0  # zero accumulator for output (will use ymm0..ymm7)
    
    # For each row:
    #   sum = 0
    #   for k = rowptr[i] to rowptr[i+1]-1:
    #       sum += val[k] * x[col[k]]
    #   y[i] = sum
    
.Lloop_rows:
    cmp     %r12, %rax         # if i >= nrows, done
    jge     .Ldone
    
    # Get rowptr[i] and rowptr[i+1]
    mov     (%r14,%rax,8), %r10   # r10 = rowptr[i]
    mov     8(%r14,%rax,8), %r11  # r11 = rowptr[i+1]
    
    # Check if row is empty
    cmp     %r11, %r10
    jge     .Lempty_row
    
    # Compute row length
    mov     %r11, %rdi
    sub     %r10, %rdi          # rdi = nnz in this row
    
    # Initialize sum = 0
    vxorpd  %ymm1, %ymm1, %ymm1
    
    # Process elements in chunks of 4 (AVX2 double)
    mov     %rdi, %r8           # r8 = remaining nnz
    mov     %r10, %rsi          # rsi = current index into col/val
    
.Lrow_loop:
    cmp     $4, %r8
    jl      .Lrow_tail
    
    # Load 4 values from val[rsi..rsi+3]
    vmovupd (%rbx,%rsi,8), %ymm2
    
    # Load 4 column indices col[rsi..rsi+3] and gather x values
    # We'll use scalar loads for indices, then build vector
    mov     (%r15,%rsi,8), %rax
    mov     8(%r15,%rsi,8), %rdx
    mov     16(%r15,%rsi,8), %rcx
    mov     24(%r15,%rsi,8), %r8
    
    vmovsd  (%r9,%rax,8), %xmm3
    vmovsd  (%r9,%rdx,8), %xmm4
    vmovsd  (%r9,%rcx,8), %xmm5
    vmovsd  (%r9,%r8,8), %xmm6
    
    vinsertf128 $1, %xmm5, %ymm3, %ymm3
    vinsertf128 $1, %xmm6, %ymm4, %ymm4
    vperm2f128 $0x20, %ymm4, %ymm3, %ymm3   # combine: ymm3 = [x0, x1, x2, x3]
    
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    
    add     $4, %rsi
    sub     $4, %r8
    jmp     .Lrow_loop
    
.Lrow_tail:
    # Handle remaining 1-3 elements
    test    %r8, %r8
    jz      .Lstore_row
    
    xor     %eax, %eax
.Ltail_loop:
    mov     (%r15,%rsi,8), %rdx
    vmovsd  (%rbx,%rsi,8), %xmm2
    vmovsd  (%r9,%rdx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    
    inc     %rsi
    inc     %rax
    cmp     %r8, %rax
    jl      .Ltail_loop
    
.Lstore_row:
    vmovsd  %xmm1, (%r9,%rax,8)  # y[i] = sum
    jmp     .Lnext_row

.Lempty_row:
    movq    $0, (%r9,%rax,8)     # y[i] = 0

.Lnext_row:
    inc     %rax                  # i++
    jmp     .Lloop_rows

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size spmv, .-spmv
