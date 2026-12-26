    .text
    .globl atax

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
atax:
    # Save non-callee-saved registers (none used here as per plan)
    
    # Clear y
    movq    %rsi, %r10          # r10 = j
    movq    %rsi, %r11
    andq    $-4, %r11           # r11 = n & ~3  (multiple of 4)
    
    xorl    %eax, %eax          # zero for storing
    
clear_y_vector:
    cmpq    %r11, %r10
    jge     clear_y_scalar
    movupd  %ymm0, (%r8,%r10,8) # store 4 zeros (ymm0 = 0)
    addq    $4, %r10
    jmp     clear_y_vector
clear_y_scalar:
    cmpq    %rsi, %r10
    jge     clear_y_done
    movsd   %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     clear_y_scalar
clear_y_done:
    
    # Initialize row loop
    movq    %rdi, %rdi          # rdi = m (already there)
    # rdx = A, r9 = tmp

row_loop:
    testq   %rdi, %rdi
    jz      done
    
    # Dot product: s = sum_j A[i][j] * x[j]
    # Use ymm1 as accumulator (zeroed)
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %r10d, %r10d        # j = 0
    
dot_vector:
    cmpq    %r11, %r10
    jge     dot_scalar
    vmovupd (%rdx,%r10,8), %ymm2
    vmovupd (%rcx,%r10,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r10
    jmp     dot_vector
    
dot_scalar:
    # Reduce ymm1 to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovddup %xmm1, %xmm1        # broadcast to both lanes (optional)
    
    # Scalar tail for dot product
    cmpq    %rsi, %r10
    jge     dot_done
dot_scalar_loop:
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %r10
    cmpq    %rsi, %r10
    jl      dot_scalar_loop
dot_done:
    # Store s to tmp[i]
    vmovsd  %xmm1, (%r9)
    
    # Broadcast s to ymm4 for y update
    vbroadcastsd (%r9), %ymm4
    
    # Update y[j] += A[i][j] * s
    xorl    %r10d, %r10d        # j = 0
    
update_vector:
    cmpq    %r11, %r10
    jge     update_scalar
    vmovupd (%rdx,%r10,8), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vmovupd (%r8,%r10,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    jmp     update_vector
    
update_scalar:
    cmpq    %rsi, %r10
    jge     update_done
update_scalar_loop:
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2   # xmm1 still holds s
    vmovsd  (%r8,%r10,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10,8)
    incq    %r10
    cmpq    %rsi, %r10
    jl      update_scalar_loop
update_done:
    
    # Advance row pointer and tmp pointer
    leaq    (%rdx,%rsi,8), %rdx  # rdx += 8*n
    addq    $8, %r9
    decq    %rdi
    jmp     row_loop
    
done:
    vzeroupper
    ret
