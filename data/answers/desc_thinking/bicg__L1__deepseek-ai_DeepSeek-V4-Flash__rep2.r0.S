.globl bicg
.text

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   stack: 8(%rsp) = r

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save m, n, and pointers
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # s
    movq    %r8,  %rbx        # q
    movq    %r9,  %rcx        # p
    movq    16(%rbp), %r9     # r
    
    # Initialize s to zero
    xorl    %eax, %eax
    movq    %r12, %rcx        # m (count for s)
.init_s:
    testq   %rcx, %rcx
    jle     .init_s_done
    movsd   %xmm0, (%r15,%rax,8)  # *s = 0.0 (xmm0 is zero)
    incq    %rax
    decq    %rcx
    jmp     .init_s
.init_s_done:
    
    # Outer loop over rows i (0 .. n-1)
    xorl    %r10d, %r10d      # i = 0
.row_loop:
    cmpq    %r13, %r10
    jge     .done
    
    # Compute q[i] = sum_j A[i*m + j] * p[j]
    # Use AVX to accumulate in 4 doubles at a time
    vxorpd  %ymm0, %ymm0, %ymm0  # zero accumulator
    
    xorl    %r11d, %r11d      # j = 0
    movq    %r12, %rax        # m
    imulq   %r10, %rax        # i*m
    leaq    (%r14,%rax,8), %r8   # row pointer: A + i*m*8
    
.col_loop:
    cmpq    %r12, %r11
    jge     .col_done
    
    # Load 4 doubles from A[i*m+j] and p[j]
    vmovupd (%r8,%r11,8), %ymm1    # A[i*m+j .. j+3]
    vmovupd (%rcx,%r11,8), %ymm2    # p[j .. j+3]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    addq    $4, %r11
    cmpq    %r12, %r11
    jl      .col_loop_scalar?   # We'll just use the regular loop; use a cleanup
    
    # If we used a multiple of 4, we're done
    jmp     .col_done
.col_loop_scalar:
    # Scalar remainder (if m not multiple of 4)
    # handled separately below
.col_done:
    # Handle remainder j < m % 4 if needed
    movq    %r12, %rax
    andq    $3, %rax          # remainder
    jz      .sum_done
    # accumulate remainder
    xorl    %edx, %edx
.rem_loop:
    cmpq    %rax, %rdx
    jge     .sum_done
    movsd   (%r8,%r11,8), %xmm1
    mulsd   (%rcx,%r11,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # add to lower part of ymm0
    incq    %r11
    incq    %rdx
    jmp     .rem_loop
.sum_done:
    # Reduce 4 accumulators
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   # gh: low + high (128-bit)
    vmovddup %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # low + high (64-bit)
    movsd   %xmm0, (%rbx,%r10,8)  # q[i] = result
    
    # Now update s[j] += r[i] * A[i][j] for all j
    movsd   (%r9,%r10,8), %xmm3   # r[i]
    vbroadcastsd %xmm3, %ymm3     # replicate r[i]
    
    xorl    %r11d, %r11d          # j = 0
.update_loop:
    cmpq    %r12, %r11
    jge     .update_done
    vmovupd (%r8,%r11,8), %ymm4   # A[i][j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4   # r[i]*A[i][j..j+3]
    vmovupd (%r15,%r11,8), %ymm5   # s[j..j+3]
    vaddpd  %ymm5, %ymm4, %ymm4   # s[j] + r[i]*A[i][j]
    vmovupd %ymm4, (%r15,%r11,8)  # store back
    addq    $4, %r11
    cmpq    %r12, %r11
    jl      .update_loop
    
    # remainder
    movq    %r12, %rax
    andq    $3, %rax
    jz      .update_done
    xorl    %edx, %edx
.update_rem:
    cmpq    %rax, %rdx
    jge     .update_done
    movsd   (%r8,%r11,8), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   (%r15,%r11,8), %xmm4
    movsd   %xmm4, (%r15,%r11,8)
    incq    %r11
    incq    %rdx
    jmp     .update_rem
.update_done:
    
    incq    %r10
    jmp     .row_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
