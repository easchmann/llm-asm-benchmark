    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp
    
    movq    %rdi, %r8         # r8 = n
    movq    %rsi, %r9         # r9 = m
    movq    %rdx, %r10        # r10 = C
    movq    %rcx, %r11        # r11 = A
    
    # Move alpha and beta to registers for use
    movsd   %xmm0, -8(%rbp)   # store alpha
    movsd   %xmm1, -16(%rbp)  # store beta
    
    # Broadcast beta to ymm register
    vbroadcastsd -16(%rbp), %ymm10
    
    # Loop i = 0 .. n-1
    xorq    %r12, %r12        # r12 = i
.Li_loop:
    cmpq    %r8, %r12
    jge     .Ldone
    
    # Compute row offset: i*n
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r10,%rax,8), %r13   # r13 = &C[i][0]
    
    # j = 0 .. i
    # Scale C[i][j] by beta for j <= i
    leaq    (%r13,%r12,8), %rdx   # rdx = &C[i][i]
    movq    %r13, %rcx            # rcx = &C[i][0]
    xorq    %r14, %r14            # r14 = j
    
    # Vectorized scaling for j = 0 .. i (using 4 doubles at a time)
    movq    %r12, %rax
    addq    $1, %rax              # count = i+1
    xorq    %rdx, %rdx
    movq    %rax, %rbx
    shrq    $2, %rbx              # num vectors
    movq    %rbx, %r15            # save vector count
    movq    %rax, %rcx
    andq    $3, %rcx              # remainder
    
    xorq    %rdx, %rdx            # vector index
.Lscale_vec:
    cmpq    %r15, %rdx
    jge     .Lscale_rem
    vmovupd (%r13,%rdx,32), %ymm0
    vmulpd  %ymm10, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rdx,32)
    incq    %rdx
    jmp     .Lscale_vec
.Lscale_rem:
    # Handle remainder
    imulq   $4, %r15, %rax
    movq    %rax, %rdx
.Lscale_rem_loop:
    cmpq    %r12, %rdx
    jg      .Lscale_done
    movsd   (%r13,%rdx,8), %xmm0
    mulsd   -16(%rbp), %xmm0
    movsd   %xmm0, (%r13,%rdx,8)
    incq    %rdx
    jmp     .Lscale_rem_loop
.Lscale_done:
    
    # Now do the k loop: for k = 0 .. m-1
    xorq    %r14, %r14            # r14 = k
.Lk_loop:
    cmpq    %r9, %r14
    jge     .Lk_done
    
    # Load alpha * A[i][k]
    movq    %r12, %rax
    imulq   %r9, %rax
    addq    %r14, %rax
    movsd   (%r11,%rax,8), %xmm15
    mulsd   -8(%rbp), %xmm15      # xmm15 = alpha * A[i][k]
    vbroadcastsd %xmm15, %ymm9    # ymm9 = [alpha*A[i][k]] * 4
    
    # For j = 0 .. i
    xorq    %r15, %r15            # r15 = j
    movq    %r12, %rax
    addq    $1, %rax              # count = i+1
    movq    %rax, %rbx
    shrq    $2, %rbx              # number of full vectors
    movq    %rbx, %rcx
    xorq    %rbx, %rbx            # vector index
    
.Lk_j_vec:
    cmpq    %rcx, %rbx
    jge     .Lk_j_rem
    
    # Load A[j][k] for 4 consecutive j values
    # Address of A[j][k]: A + (j*m + k)*8
    movq    %rbx, %rdx
    shlq    $2, %rdx              # vector offset in j
    movq    %rdx, %rax
    imulq   %r9, %rax
    addq    %r14, %rax
    leaq    (%r11,%rax,8), %rsi
    vmovupd (%rsi), %ymm0         # A[j][k], A[j+1][k], A[j+2][k], A[j+3][k]
    
    # Multiply by ymm9 (alpha*A[i][k])
    vmulpd  %ymm9, %ymm0, %ymm1
    
    # Add to C[i][j..j+3]
    vmovupd (%r13,%rdx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rdx,8)
    
    incq    %rbx
    jmp     .Lk_j_vec
    
.Lk_j_rem:
    # Handle remainder j values
    movq    %rbx, %rdx
    shlq    $2, %rdx
.Lk_j_rem_loop:
    cmpq    %r12, %rdx
    jg      .Lk_j_done
    # Compute C[i][j] += alpha * A[i][k] * A[j][k]
    movq    %r12, %rax
    imulq   %r9, %rax
    addq    %r14, %rax
    movsd   (%r11,%rax,8), %xmm0  # A[i][k]
    mulsd   -8(%rbp), %xmm0       # alpha*A[i][k]
    movq    %rdx, %rax
    imulq   %r9, %rax
    addq    %r14, %rax
    mulsd   (%r11,%rax,8), %xmm0  # * A[j][k]
    addsd   (%r13,%rdx,8), %xmm0
    movsd   %xmm0, (%r13,%rdx,8)
    incq    %rdx
    jmp     .Lk_j_rem_loop
.Lk_j_done:
    
    incq    %r14
    jmp     .Lk_loop
.Lk_done:
    
    incq    %r12
    jmp     .Li_loop
    
.Ldone:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size syrk, .-syrk
