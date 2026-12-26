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

    # After 5 pushes + 1 sub: stack offset = 48 bytes
    # Original [rsp+8] is now at [rsp+48]
    # Move arguments to callee-saved registers
    movq    %rdi, %rbx          # m
    movq    %rsi, %r12          # n
    movq    %rdx, %r13          # A (base)
    movq    %rcx, %r14          # s (base)
    movq    %r8,  %r15          # q (base)
    movq    %r9,  %r10          # p (in caller-saved, will move to r11)
    movq    48(%rsp), %r11      # r (in caller-saved, will move to r9)
    
    # Now move p and r to safe caller-saved registers we'll manage
    # Use r9 for r (since original r9 is done) and rbp replaced by r11
    movq    %r10, %rbp          # p - but wait, rbp needs to be preserved
    # Actually, let's not use rbp at all. Use r11 for r and keep p in r10.
    movq    %r11, %r9           # r now in r9
    
    # So: r9 = r, r10 = p, r11 = scratch

    # ------------------------------------------------------------------
    # Compute s = A^T * r
    # s[j] = sum_i A[i*m+j] * r[i]
    # ------------------------------------------------------------------
    
    # Zero out s[0..m-1]
    testq   %rbx, %rbx
    jle     .L_s_start
    xorps   %xmm0, %xmm0
    movq    %rbx, %rcx          # m in rcx
    movq    %r14, %rdx          # s in rdx
.L_zero_s:
    movsd   %xmm0, 0(%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_zero_s

.L_s_start:
    # outer loop over i (0..n-1), i in rax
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
    movq    %rbx, %rdi          # remaining m
    movq    %r14, %rdx          # s base

    # vector 4-wide loop
    cmpq    $4, %rdi
    jl      .L_s_scalar

.L_s_vec4:
    leaq    (%rsi,%rcx,8), %r8      # &A[i*m + j]
    leaq    (%rdx,%rcx,8), %r11     # &s[j]
    vmovupd (%r8), %ymm0            # load 4 A values
    vbroadcastsd %xmm1, %ymm2       # broadcast r[i]
    vmulpd  %ymm2, %ymm0, %ymm0     # A* r[i]
    vaddpd  (%r11), %ymm0, %ymm0    # add to s[j..j+3]
    vmovupd %ymm0, (%r11)           # store back
    addq    $4, %rcx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .L_s_vec4

    # scalar remainder
.L_s_scalar:
    testq   %rdi, %rdi
    jle     .L_s_scalar_done
.L_s_scalar_loop:
    movsd   (%rsi,%rcx,8), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   (%rdx,%rcx,8), %xmm0
    movsd   %xmm0, (%rdx,%rcx,8)
    incq    %rcx
    decq    %rdi
    jnz     .L_s_scalar_loop
.L_s_scalar_done:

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

    # accumulator for q[i]
    vxorpd  %ymm0, %ymm0, %ymm0   # zero accumulator

    # inner loop over j, vectorized 4 at a time
    xorl    %ecx, %ecx          # j = 0
    movq    %rbx, %rdi          # remaining m
    movq    %r10, %rdx          # p base

    cmpq    $4, %rdi
    jl      .L_q_scalar

.L_q_vec4:
    leaq    (%rsi,%rcx,8), %r8
    leaq    (%rdx,%rcx,8), %r11
    vmovupd (%r8), %ymm1            # A values
    vmovupd (%r11), %ymm2           # p values
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0     # accumulate
    addq    $4, %rcx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .L_q_vec4

    # scalar remainder (after vector part)
.L_q_scalar:
    testq   %rdi, %rdi
    jle     .L_q_reduce

.L_q_scalar_loop:
    movsd   (%rsi,%rcx,8), %xmm1
    movsd   (%rdx,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # add to low part of xmm0 (ymm0 low)
    incq    %rcx
    decq    %rdi
    jnz     .L_q_scalar_loop

.L_q_reduce:
    # horizontal sum of ymm0 (4 doubles) -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vshufpd $0x01, %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)    # q[i] = result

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
