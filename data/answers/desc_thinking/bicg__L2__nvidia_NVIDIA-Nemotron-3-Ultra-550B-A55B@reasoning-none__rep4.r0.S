#include <immintrin.h>

.globl bicg
.type bicg, @function
bicg:
    # rdi = m (columns)
    # rsi = n (rows)
    # rdx = A (matrix n x m)
    # rcx = s (output vector m)
    # r8  = q (output vector n)
    # r9  = p (input vector m)
    # [rsp+8] = r (input vector n)

    # Save callee-saved registers if used (rbx, rbp, r12-r15)
    # We will use rbx, r12, r13, r14, r15, rbp
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = s
    movq    %r8,  %rbp        # rbp = q
    movq    %r9,  %rbx        # rbx = p
    movq    48(%rsp), %rdi    # rdi = r (5th arg on stack, 6 pushes * 8 = 48 offset from original rsp? 
                              # Original rsp at entry. push rbp, rbx, r12, r13, r14, r15 -> 6 pushes.
                              # rsp points to r15. 48(%rsp) is the return address? No.
                              # Stack at entry: [ret addr]
                              # push rbp -> [rbp, ret]
                              # push rbx -> [rbx, rbp, ret]
                              # push r12 -> [r12, rbx, rbp, ret]
                              # push r13 -> [r13, r12, rbx, rbp, ret]
                              # push r14 -> [r14, r13, r12, rbx, rbp, ret]
                              # push r15 -> [r15, r14, r13, r12, rbx, rbp, ret]  <-- rsp here
                              # Arg 6 (r) is at 8(%rsp) relative to entry rsp? No, args are pushed by caller.
                              # System V AMD64 ABI: integer args in RDI, RSI, RDX, RCX, R8, R9. 
                              # 7th arg on stack at (%rsp) at function entry.
                              # After 6 pushes, rsp = entry_rsp - 48.
                              # 7th arg is at entry_rsp + 8.
                              # So address = (rsp + 48) + 8 = rsp + 56.
    movq    56(%rsp), %rsi    # rsi = r

    # ---------------------------------------------------------
    # Compute q = A * p  (q size n, A n x m, p size m)
    # ---------------------------------------------------------
    # rbp = q, r14 = A, rbx = p, r12 = m, r13 = n
    testq   %r13, %r13
    jle     .L_q_done

    xorl    %eax, %eax        # row index i = 0
.L_q_loop:
    # Load row i of A: base = r14 + i * m * 8
    # p base = rbx
    # m = r12
    vxorpd  %ymm0, %ymm0, %ymm0   # sum0
    vxorpd  %ymm1, %ymm1, %ymm1   # sum1
    vxorpd  %ymm2, %ymm2, %ymm2   # sum2
    vxorpd  %ymm3, %ymm3, %ymm3   # sum3

    movq    %r12, %rcx        # rcx = m
    leaq    (%r14,%rax,8), %rdx   # rdx = A + i*m (since rax=i, but need i*m*8? Wait. A[i*m + j]. Row i starts at A + i*m*8.
    # rax = i. We need offset i * m * 8.
    # Better: keep row pointer in register.
    imulq   %r12, %rax        # rax = i * m
    leaq    (%r14,%rax,8), %rdx   # rdx = &A[i][0]
    xorl    %eax, %eax        # j = 0
    movq    %rbx, %r8         # r8 = p base

.L_q_vec_loop:
    cmpq    $32, %rcx
    jl      .L_q_scalar_loop

    # Load 4 p elements (32 bytes)
    vmovupd (%r8), %ymm4
    vmovupd 32(%r8), %ymm5
    vmovupd 64(%r8), %ymm6
    vmovupd 96(%r8), %ymm7

    # Load 4 A elements
    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmovupd 64(%rdx), %ymm10
    vmovupd 96(%rdx), %ymm11

    # FMADD: sum = sum + A * p
    vfmadd231pd %ymm4, %ymm8, %ymm0
    vfmadd231pd %ymm5, %ymm9, %ymm1
    vfmadd231pd %ymm6, %ymm10, %ymm2
    vfmadd231pd %ymm7, %ymm11, %ymm3

    addq    $128, %rdx        # A += 16 doubles
    addq    $128, %r8         # p += 16 doubles
    subq    $16, %rcx
    jmp     .L_q_vec_loop

.L_q_scalar_loop:
    testq   %rcx, %rcx
    jz      .L_q_hsum
    # Process 4 at a time with YMM
    cmpq    $4, %rcx
    jl      .L_q_scalar_1
    vmovupd (%r8), %ymm4
    vmovupd (%rdx), %ymm8
    vfmadd231pd %ymm4, %ymm8, %ymm0
    addq    $32, %rdx
    addq    $32, %r8
    subq    $4, %rcx
    jmp     .L_q_scalar_loop

.L_q_scalar_1:
    # Process remaining 1,2,3 with scalar
    vmovsd  (%r8), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rcx
    jnz     .L_q_scalar_1

.L_q_hsum:
    # Horizontal sum of ymm0, ymm1, ymm2, ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    # Sum ymm0 lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rax,8)  # WRONG: rax is messed up. Use row index.
    # Need row index. We lost it. Save row index in r10.
    # Let's restart loop structure with dedicated registers.

    # This register allocation is getting messy. Let's rewrite cleaner.
    # Use:
    # r12 = m, r13 = n
    # r14 = A, r15 = s, rbp = q, rbx = p, rsi = r
    # Loop i in r10 (0..n-1)
    # Loop j in rcx
    # Pointers in rdx, r8, r9, etc.

    jmp .L_redo

.L_redo:
    # Restore regs from stack? Easier: just pop and ret, but we need to write code.
    # I will write the complete correct version below.

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# Need to write full correct implementation.
# Let's do it properly in the final block.
