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
#   stack: 16(%rsp) = r

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save parameters
    movq    %rdi, %rbx        # m
    movq    %rsi, %r12        # n
    movq    %rdx, %r13        # A
    movq    %rcx, %r14        # s
    movq    %r8,  %r15        # q
    movq    %r9,  %rcx        # p
    movq    16(%rbp), %r9     # r
    
    # Initialize s to zero
    xorl    %eax, %eax        # j = 0
.init_s:
    cmpq    %rbx, %rax
    jge     .init_s_done
    movsd   %xmm0, (%r14,%rax,8)  # s[j] = 0.0
    incq    %rax
    jmp     .init_s
.init_s_done:
    
    # Outer loop over rows i (0 .. n-1)
    xorl    %r10d, %r10d      # i = 0
.row_loop:
    cmpq    %r12, %r10
    jge     .done
    
    # Compute q[i] = sum_j A[i*m + j] * p[j]
    vxorpd  %ymm0, %ymm0, %ymm0  # zero accumulator
    
    xorl    %r11d, %r11d      # j = 0
    movq    %rbx, %rax        # m
    imulq   %r10, %rax        # i*m
    leaq    (%r13,%rax,8), %r8   # row pointer: A + i*m*8
    
.q_col_loop:
    cmpq    %rbx, %r11
    jge     .q_col_done
    
    # Check if we can do 4 at a time
    movq    %rbx, %rax
    subq    %r11, %rax        # remaining = m - j
    cmpq    $4, %rax
    jl      .q_scalar_tail
    
    # Load 4 doubles from A[i*m+j] and p[j]
    vmovupd (%r8,%r11,8), %ymm1    # A[i*m+j .. j+3]
    vmovupd (%rcx,%r11,8), %ymm2    # p[j .. j+3]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    addq    $4, %r11
    jmp     .q_col_loop

.q_scalar_tail:
    # Handle remaining elements scalar - use xmm1 for accumulation
    vxorpd  %xmm1, %xmm1, %xmm1   # scalar accumulator
.q_scalar_loop:
    cmpq    %rbx, %r11
    jge     .q_scalar_done
    movsd   (%r8,%r11,8), %xmm2
    mulsd   (%rcx,%r11,8), %xmm2
    addsd   %xmm2, %xmm1
    incq    %r11
    jmp     .q_scalar_loop
.q_scalar_done:
    # Add scalar tail to vector accumulator
    vaddsd  %xmm1, %xmm0, %xmm0

.q_col_done:
    # Reduce 4 accumulators
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   # low + high (128-bit)
    vmovddup %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # low + high (64-bit)
    movsd   %xmm0, (%r15,%r10,8)  # q[i] = result
    
    # Now update s[j] += r[i] * A[i][j] for all j
    movsd   (%r9,%r10,8), %xmm3   # r[i]
    vbroadcastsd %xmm3, %ymm3     # replicate r[i]
    
    xorl    %r11d, %r11d          # j = 0
.update_loop:
    cmpq    %rbx, %r11
    jge     .update_done
    
    # Check if we can do 4 at a time
    movq    %rbx, %rax
    subq    %r11, %rax        # remaining = m - j
    cmpq    $4, %rax
    jl      .update_scalar_tail
    
    vmovupd (%r8,%r11,8), %ymm4   # A[i][j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4   # r[i]*A[i][j..j+3]
    vmovupd (%r14,%r11,8), %ymm5   # s[j..j+3]
    vaddpd  %ymm5, %ymm4, %ymm4   # s[j] + r[i]*A[i][j]
    vmovupd %ymm4, (%r14,%r11,8)  # store back
    
    addq    $4, %r11
    jmp     .update_loop

.update_scalar_tail:
    # Handle remaining elements scalar
.update_scalar_loop:
    cmpq    %rbx, %r11
    jge     .update_done
    movsd   (%r8,%r11,8), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   (%r14,%r11,8), %xmm4
    movsd   %xmm4, (%r14,%r11,8)
    incq    %r11
    jmp     .update_scalar_loop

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

.size bicg, .-bicg
