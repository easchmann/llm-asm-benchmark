.globl mm3
.text

# void mm3(
#   long ni,      // rdi
#   long nj,      // rsi
#   long nk,      // rdx
#   long nl,      // rcx
#   long nm,      // r8
#   double *E,    // r9
#   const double *A,   // 8(%rsp)
#   const double *B,   // 16(%rsp)
#   double *F,    // 24(%rsp)
#   const double *C,   // 32(%rsp)
#   const double *D,   // 40(%rsp)
#   double *G     // 48(%rsp)
# )

mm3:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp                     # align stack

    # Save arguments
    movq  %rdi, %r12                   # ni
    movq  %rsi, %r13                   # nj
    movq  %rdx, %r14                   # nk
    movq  %rcx, %r15                   # nl
    movq  %r8,  %rbx                   # nm
    movq  %r9,  %r10                   # E (will use r10 as E pointer)

    # Get stack arguments
    movq  16(%rbp), %r11               # A
    movq  24(%rbp), %rax               # B
    movq  32(%rbp), %rcx               # F
    movq  40(%rbp), %rdx               # C
    movq  48(%rbp), %rsi               # D
    movq  56(%rbp), %rdi               # G

    # Save pointers in callee-saved registers
    pushq %r11                          # A
    pushq %rax                          # B
    pushq %rcx                          # F
    pushq %rdx                          # C
    pushq %rsi                          # D
    pushq %rdi                          # G

    # -------------------------------------------------
    # 1) E = A * B   (ni x nj)
    # -------------------------------------------------
    movq  %r12, %r8                    # i loop limit
    xorl  %r9d, %r9d                   # i = 0
.L1_i:
    movq  %r13, %r10                   # nj
    xorl  %r11d, %r11d                 # j = 0
.L1_j:
    # E[i*nj + j] = 0.0
    movq  %r9, %rax
    imulq %r13, %rax
    addq  %r11, %rax
    leaq  (,%rax,8), %rax             # offset in bytes
    # Get E pointer from stack (saved at 8(%rbp)-we'll use frame)
    movq  8(%rbp), %rsi               # This is wrong - need to get E from where we saved it
    # Let's recompute properly - E is at original r9, save it on stack
    # Actually, we saved E in r10 earlier. Use that.
    vxorpd %ymm0, %ymm0, %ymm0
    movq  %r10, %rsi
    movsd %xmm0, (%rsi,%rax)          # store zero to E[i*nj+j]
    
    xorl  %ecx, %ecx                  # k = 0
.L1_k:
    # sum += A[i*nk + k] * B[k*nj + j]
    movq  %r9, %rax
    imulq %r14, %rax
    addq  %rcx, %rax
    leaq  (,%rax,8), %rax
    # Get A pointer
    movq  16(%rbp), %rsi              # A
    movsd (%rsi,%rax), %xmm1
    
    movq  %rcx, %rdx
    imulq %r13, %rdx
    addq  %r11, %rdx
    leaq  (,%rdx,8), %rdx
    # Get B pointer
    movq  24(%rbp), %rsi              # B
    movsd (%rsi,%rdx), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq  %rcx
    cmpq  %r14, %rcx
    jl    .L1_k

    movq  %r9, %rax
    imulq %r13, %rax
    addq  %r11, %rax
    leaq  (,%rax,8), %rax
    movq  %r10, %rsi                  # E
    movsd %xmm0, (%rsi,%rax)

    incq  %r11
    cmpq  %r13, %r11
    jl    .L1_j

    incq  %r9
    cmpq  %r12, %r9
    jl    .L1_i

    # -------------------------------------------------
    # 2) F = C * D   (nj x nl)
    # -------------------------------------------------
    movq  %r13, %r8                    # i loop limit
    xorl  %r9d, %r9d
.L2_i:
    movq  %r15, %r10                   # nl
    xorl  %r11d, %r11d
.L2_j:
    # F[i*nl + j] = 0.0
    movq  %r9, %rax
    imulq %r15, %rax
    addq  %r11, %rax
    leaq  (,%rax,8), %rax
    movq  32(%rbp), %rsi              # F
    vxorpd %ymm0, %ymm0, %ymm0
    movsd %xmm0, (%rsi,%rax)
    
    xorl  %ecx, %ecx                  # k = 0
.L2_k:
    # sum += C[i*nm + k] * D[k*nl + j]
    movq  %r9, %rax
    imulq %rbx, %rax
    addq  %rcx, %rax
    leaq  (,%rax,8), %rax
    movq  40(%rbp), %rsi              # C
    movsd (%rsi,%rax), %xmm1
    
    movq  %rcx, %rdx
    imulq %r15, %rdx
    addq  %r11, %rdx
    leaq  (,%rdx,8), %rdx
    movq  48(%rbp), %rsi              # D
    movsd (%rsi,%rdx), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq  %rcx
    cmpq  %rbx, %rcx
    jl    .L2_k

    movq  %r9, %rax
    imulq %r15, %rax
    addq  %r11, %rax
    leaq  (,%rax,8), %rax
    movq  32(%rbp), %rsi              # F
    movsd %xmm0, (%rsi,%rax)

    incq  %r11
    cmpq  %r15, %r11
    jl    .L2_j

    incq  %r9
    cmpq  %r13, %r9
    jl    .L2_i

    # -------------------------------------------------
    # 3) G = E * F   (ni x nl)
    # -------------------------------------------------
    movq  %r12, %r8
    xorl  %r9d, %r9d
.L3_i:
    movq  %r15, %r10
    xorl  %r11d, %r11d
.L3_j:
    # G[i*nl + j] = 0.0
    movq  %r9, %rax
    imulq %r15, %rax
    addq  %r11, %rax
    leaq  (,%rax,8), %rax
    movq  56(%rbp), %rsi              # G
    vxorpd %ymm0, %ymm0, %ymm0
    movsd %xmm0, (%rsi,%rax)
    
    xorl  %ecx, %ecx                  # k = 0
.L3_k:
    # sum += E[i*nj + k] * F[k*nl + j]
    movq  %r9, %rdx
    imulq %r13, %rdx
    addq  %rcx, %rdx
    leaq  (,%rdx,8), %rdx
    movq  8(%rbp), %rsi               # E
    movsd (%rsi,%rdx), %xmm1
    
    movq  %rcx, %rdx
    imulq %r15, %rdx
    addq  %r11, %rdx
    leaq  (,%rdx,8), %rdx
    movq  32(%rbp), %rsi              # F
    movsd (%rsi,%rdx), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq  %rcx
    cmpq  %r13, %rcx
    jl    .L3_k

    movq  %r9, %rax
    imulq %r15, %rax
    addq  %r11, %rax
    leaq  (,%rax,8), %rax
    movq  56(%rbp), %rsi              # G
    movsd %xmm0, (%rsi,%rax)

    incq  %r11
    cmpq  %r15, %r11
    jl    .L3_j

    incq  %r9
    cmpq  %r12, %r9
    jl    .L3_i

    # Restore and return
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
.size mm3, .-mm3
