    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # align stack to 16 bytes

    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = L (base)
    movq    %rdx, %r14        # r14 = x
    movq    %rcx, %r15        # r15 = y

    # Handle small n (n <= 8) with scalar code
    cmpq    $8, %r12
    jg      .Llarge_n

    # Scalar implementation for small n
    xorl    %ebp, %ebp        # i = 0
.Lsmall_i_loop:
    xorpd   %xmm0, %xmm0      # sum = 0.0
    xorl    %ebx, %ebx        # j = 0
.Lsmall_j_loop:
    movq    %r13, %rax        # L base
    movq    %r12, %rcx        # n
    imulq   %rbp, %rcx        # i*n
    addq    %rbx, %rcx        # i*n + j
    movsd   (%rax,%rcx,8), %xmm1   # L[i*n+j]
    mulsd   (%r14,%rbx,8), %xmm1   # * x[j]
    addsd   %xmm1, %xmm0
    incq    %rbx
    cmpq    %rbp, %rbx
    jle     .Lsmall_j_loop
    movsd   %xmm0, (%r15,%rbp,8)   # y[i] = sum
    incq    %rbp
    cmpq    %r12, %rbp
    jl      .Lsmall_i_loop
    jmp     .Ldone

.Llarge_n:
    # Block size = 4 (process 4 rows at a time when possible)
    
    # First handle full blocks of 4 rows
    xorl    %ebp, %ebp        # i = 0 (block start index)
    movq    %r12, %rax
    andq    $-4, %rax         # n aligned down to multiple of 4
    movq    %rax, %r8         # r8 = n_blocks_end (i < this)
    
.Lblock_loop:
    cmpq    %r8, %rbp
    jge     .Lremaining
    
    # Process rows i, i+1, i+2, i+3
    movq    %rbp, %r9         # r9 = i
    movq    %r9, %rax
    imulq   %r12, %rax        # i*n
    leaq    (%r13,%rax,8), %r10    # L + i*n
    
    # Initialize accumulators to 0
    vxorpd  %ymm0, %ymm0, %ymm0   # row i
    vxorpd  %ymm1, %ymm1, %ymm1   # row i+1
    vxorpd  %ymm2, %ymm2, %ymm2   # row i+2
    vxorpd  %ymm3, %ymm3, %ymm3   # row i+3
    
    # Process columns j in chunks of 4 (AVX2)
    xorl    %ebx, %ebx        # j = 0
.Linner_loop:
    cmpq    %rbp, %rbx
    jg      .Linner_done      # stop when j > i (only process j <= i)
    
    # Check if we can do 4 elements at once
    leaq    4(%rbx), %rax
    cmpq    %rbp, %rax
    jg      .Lscalar_cols     # if j+4 > i, do scalar
    
    # Load x[j..j+3]
    vmovupd (%r14,%rbx,8), %ymm4
    
    # Row i: L[i*n + j..j+3]
    vmovupd (%r10,%rbx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    
    # Row i+1: L[(i+1)*n + j..j+3]
    movq    %r12, %rax
    imulq   $8, %rax
    addq    %r10, %rax
    vmovupd (%rax,%rbx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    
    # Row i+2: L[(i+2)*n + j..j+3]
    movq    %r12, %rax
    imulq   $16, %rax
    addq    %r10, %rax
    vmovupd (%rax,%rbx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    
    # Row i+3: L[(i+3)*n + j..j+3]
    movq    %r12, %rax
    imulq   $24, %rax
    addq    %r10, %rax
    vmovupd (%rax,%rbx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    
    addq    $4, %rbx
    jmp     .Linner_loop
    
.Lscalar_cols:
    # Process remaining elements for current i block
    movq    %rbx, %rcx
.Lscalar_j:
    cmpq    %rbp, %rcx
    jg      .Linner_done
    
    movq    (%r14,%rcx,8), %xmm4   # x[j]
    
    # Row i
    movsd   (%r10,%rcx,8), %xmm5
    mulsd   %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    
    # Row i+1 (if exists)
    movq    %r12, %rax
    imulq   $8, %rax
    addq    %r10, %rax
    movsd   (%rax,%rcx,8), %xmm5
    mulsd   %xmm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    
    # Row i+2 (if exists)
    movq    %r12, %rax
    imulq   $16, %rax
    addq    %r10, %rax
    movsd   (%rax,%rcx,8), %xmm5
    mulsd   %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    
    # Row i+3 (if exists)
    movq    %r12, %rax
    imulq   $24, %rax
    addq    %r10, %rax
    movsd   (%rax,%rcx,8), %xmm5
    mulsd   %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    
    incq    %rcx
    jmp     .Lscalar_j
    
.Linner_done:
    # Store results for rows i..i+3
    vmovsd  %xmm0, (%r15,%rbp,8)
    leaq    1(%rbp), %rax
    vmovsd  %xmm1, (%r15,%rax,8)
    leaq    2(%rbp), %rax
    vmovsd  %xmm2, (%r15,%rax,8)
    leaq    3(%rbp), %rax
    vmovsd  %xmm3, (%r15,%rax,8)
    
    addq    $4, %rbp
    jmp     .Lblock_loop
    
.Lremaining:
    # Process remaining rows (i = r8 to n-1)
    movq    %r8, %rbp
.Lrem_i_loop:
    cmpq    %r12, %rbp
    jge     .Ldone
    
    xorpd   %xmm0, %xmm0      # sum = 0.0
    xorl    %ebx, %ebx        # j = 0
.Lrem_j_loop:
    cmpq    %rbp, %rbx
    jg      .Lrem_j_done
    movq    %r13, %rax
    movq    %r12, %rcx
    imulq   %rbp, %rcx
    addq    %rbx, %rcx
    movsd   (%rax,%rcx,8), %xmm1
    mulsd   (%r14,%rbx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rbx
    jmp     .Lrem_j_loop
.Lrem_j_done:
    movsd   %xmm0, (%r15,%rbp,8)
    incq    %rbp
    jmp     .Lrem_i_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size trmv, .-trmv
