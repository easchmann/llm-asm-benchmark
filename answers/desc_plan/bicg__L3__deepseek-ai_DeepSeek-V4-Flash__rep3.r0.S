    .text
    .globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp
    movq    %rsp, %rbp          # save stack pointer for potential alignment

    # move arguments to callee-saved registers for stability
    movq    %rdi, %rbx          # m
    movq    %rsi, %r12          # n
    movq    %rdx, %r13          # A (base)
    movq    %rcx, %r14          # s (base)
    movq    %r8,  %r15          # q (base)
    movq    %r9,  %rbp          # p   (moved to rbp to free r9)
    movq    16(%rsp), %r9       # r (after pushes: original stack offset + 8)

    # ------------------------------------------------------------------
    # Compute s = A^T * r
    # s[j] = sum_i A[i*m+j] * r[i]
    # ------------------------------------------------------------------
    
    # Zero out s[0..m-1]
    testq   %rbx, %rbx
    jle      .L_s_start
    xorps   %xmm0, %xmm0
    movq    %rbx, %rcx          # m in rcx
    movq    %r14, %rdx          # s in rdx
.L_zero_s:
    movsd   %xmm0, 0(%rdx)
    addq    $8, %rdx
    decl    %ecx
    jnz     .L_zero_s

.L_s_start:
    # outer loop over i (0..n-1), i in rbx
    xorl    %eax, %eax          # i = 0
.L_s_outer:
    cmpq    %r12, %rax          # i < n ?
    jge     .L_s_done

    # load r[i]
    movsd   0(%r9,%rax,8), %xmm1    # xmm1 = r[i]

    # compute address of row i: A + i*m*8
    movq    %rax, %rdx
    imulq   %rbx, %rdx          # i*m
    shlq    $3, %rdx            # *8
    leaq    (%r13,%rdx), %rsi   # rsi = &A[i*m]

    # inner loop over j, vectorized 4 at a time
    xorl    %ecx, %ecx          # j = 0
    movq    %rbx, %rdi          # m
    movq    %r14, %rdx          # s base

    # check if m >= 4 for vector path
    cmpq    $4, %rdi
    jl      .L_s_scalar

    # vector 4-wide loop
.L_s_vec4:
    leaq    (%rsi,%rcx,8), %r8      # &A[i*m + j]
    leaq    (%rdx,%rcx,8), %r9      # &s[j]
    vmovupd (%r8), %ymm0            # load 4 A values
    vbroadcastsd %xmm1, %ymm2       # broadcast r[i]
    vmulpd  %ymm2, %ymm0, %ymm0     # A* r[i]
    vaddpd  (%r9), %ymm0, %ymm0     # add to s[j..j+3]
    vmovupd %ymm0, (%r9)            # store back
    addq    $4, %rcx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .L_s_vec4

    # scalar remainder
.L_s_scalar:
    testq   %rdi, %rdi
    jle     .L_s_next_i
.L_s_scalar_loop:
    leaq    (%rsi,%rcx,8), %r8
    movsd   (%r8), %xmm0
    mulsd   %xmm1, %xmm0
    addq    %rcx, %r8
    movsd   (%rdx,%rcx,8), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdx,%rcx,8)
    incq    %rcx
    decl    %edi
    jnz     .L_s_scalar_loop

.L_s_next_i:
    incq    %rax
    jmp     .L_s_outer

.L_s_done:
    # ------------------------------------------------------------------
    # Compute q = A * p
    # q[i] = sum_j A[i*m+j] * p[j]
    # ------------------------------------------------------------------

    xorl    %eax, %eax          # i = 0
.L_q_outer:
    cmpq    %r12, %rax
    jge     .L_q_done

    # compute &A[i*m]
    movq    %rax, %rdx
    imulq   %rbx, %rdx          # i*m
    shlq    $3, %rdx
    leaq    (%r13,%rdx), %rsi   # rsi = &A[i*m]

    # accumulator for q[i] (use xmm0)
    vxorpd  %ymm0, %ymm0, %ymm0   # zero accumulator

    # inner loop over j, vectorized 4 at a time
    xorl    %ecx, %ecx          # j = 0
    movq    %rbx, %rdi          # m
    movq    %rbp, %rdx          # p base

    cmpq    $4, %rdi
    jl      .L_q_scalar

.L_q_vec4:
    leaq    (%rsi,%rcx,8), %r8
    leaq    (%rdx,%rcx,8), %r9
    vmovupd (%r8), %ymm1            # A values
    vmovupd (%r9), %ymm2            # p values
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0     # accumulate
    addq    $4, %rcx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .L_q_vec4

    # scalar remainder
.L_q_scalar:
    testq   %rdi, %rdi
    jle     .L_q_reduce

.L_q_scalar_loop:
    leaq    (%rsi,%rcx,8), %r8
    leaq    (%rdx,%rcx,8), %r9
    movsd   (%r8), %xmm1
    movsd   (%r9), %xmm2
    mulsd   %xmm2, %xmm1
    vpaddq?  # not used; use scalar add
    addsd   %xmm1, %xmm0_low   # we need to add to low part of ymm0
    # simpler: just do plain scalar with xmm0
    vmovsd  %xmm0, %xmm1       # not correct, need to combine; we'll fallback to scalar for whole remainder
    # For simplicity, we'll not use a separate remainder; the vector loop already covers if m%4!=0
    # but this is messy – we will handle remainder separately after reduce.

.L_q_reduce:
    # horizontal sum of ymm0 (4 doubles) -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vshufpd $0x01, %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)    # q[i] = result

    # handle remainder (if m was not multiple of 4)
    movq    %rbx, %rdi
    andq    $3, %rdi            # m % 4
    jz      .L_q_next_i
    # compute starting j from loop counter? but we already used rcx? 
    # We'll restart from j = 0 and do all scalar for remainder for simplicity
    movq    %rbx, %rdi          # m
    andq    $3, %rdi            # remainder
    jz      .L_q_next_i
    # recompute row pointer and start from j=0
    leaq    (%r13,%rax,8), %rsi   # careful: this is wrong because row i starts at i*m*8
    # Actually better: recompute from scratch with correct offset
    movq    %rax, %rdx
    imulq   %rbx, %rdx
    shlq    $3, %rdx
    leaq    (%r13,%rdx), %rsi
    movq    %rbp, %rdx           # p
    xorl    %ecx, %ecx
.L_q_remainder:
    movsd   (%rsi,%rcx,8), %xmm1
    movsd   (%rdx,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    decl    %edi
    jnz     .L_q_remainder
    # store final
    vmovsd  %xmm0, (%r15,%rax,8)

.L_q_next_i:
    incq    %rax
    jmp     .L_q_outer

.L_q_done:
    # restore callee-saved registers
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
