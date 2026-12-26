# x86-64 AT&T syntax, SysV ABI
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)

.text
.globl mm3
.type mm3, @function

# Generic triple-nested multiply:
#   outer bound  -> %r8
#   mid   bound  -> %r9
#   inner bound  -> %r10
#   dest  base   -> %r11   (ni x mid output matrix, row stride = mid bound (%r9))
#   left  base   -> %rbx   (outer x inner matrix, row stride = inner bound (%r10))
#   right base   -> %rcx   (inner x mid matrix, row stride = mid bound (%r9))
#
# Computes: for i in [0,outer): for j in [0,mid): dest[i*mid+j] =
#               sum_{k in [0,inner)} left[i*inner+k] * right[k*mid+j]
.macro MATMUL suffix
    movq %rbx, %rbp        # pLeftRow  = left base
    movq %r11, %r12        # pDestRow  = dest base
    xorq %rdi, %rdi        # i = 0
.Louter_i_\suffix:
    cmpq %r8, %rdi
    jge .Louter_i_end_\suffix
    movq %rcx, %r13        # pRightCol = right base (column 0)
    movq %r12, %rax        # pDestElt  = pDestRow
    xorq %rsi, %rsi        # j = 0
.Louter_j_\suffix:
    cmpq %r9, %rsi
    jge .Louter_j_end_\suffix
    movq %rbp, %r14        # pLeftK  = pLeftRow
    movq %r13, %r15        # pRightK = pRightCol
    pxor %xmm0, %xmm0      # sum = 0
    xorq %rdx, %rdx        # k = 0
.Linner_k_\suffix:
    cmpq %r10, %rdx
    jge .Linner_k_end_\suffix
    movsd (%r14), %xmm1
    mulsd (%r15), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r14              # next column within left row
    leaq (%r15,%r9,8), %r15    # next row within right matrix
    incq %rdx
    jmp .Linner_k_\suffix
.Linner_k_end_\suffix:
    movsd %xmm0, (%rax)
    addq $8, %rax               # next dest element
    addq $8, %r13                # next column in right matrix
    incq %rsi
    jmp .Louter_j_\suffix
.Louter_j_end_\suffix:
    leaq (%rbp,%r10,8), %rbp     # next row in left matrix
    leaq (%r12,%r9,8), %r12      # next row in dest matrix
    incq %rdi
    jmp .Louter_i_\suffix
.Louter_i_end_\suffix:
.endm

mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $48, %rsp

    # Save register-passed args into local slots (stack-passed ones stay
    # put in the caller's frame and are re-read via fixed offsets below).
    movq %rdi, 0(%rsp)    # ni
    movq %rsi, 8(%rsp)    # nj
    movq %rdx, 16(%rsp)   # nk
    movq %rcx, 24(%rsp)   # nl
    movq %r8, 32(%rsp)    # nm
    movq %r9, 40(%rsp)    # E

    # Stack-passed args (relative to current %rsp, after 6 pushes + sub 48):
    #   A at 104(%rsp), B at 112(%rsp), F at 120(%rsp),
    #   C at 128(%rsp), D at 136(%rsp), G at 144(%rsp)

    # ---- Phase 1: E = A * B  (outer=ni, mid=nj, inner=nk) ----
    movq 0(%rsp), %r8
    movq 8(%rsp), %r9
    movq 16(%rsp), %r10
    movq 40(%rsp), %r11
    movq 104(%rsp), %rbx
    movq 112(%rsp), %rcx
    MATMUL 1

    # ---- Phase 2: F = C * D  (outer=nj, mid=nl, inner=nm) ----
    movq 8(%rsp), %r8
    movq 24(%rsp), %r9
    movq 32(%rsp), %r10
    movq 120(%rsp), %r11
    movq 128(%rsp), %rbx
    movq 136(%rsp), %rcx
    MATMUL 2

    # ---- Phase 3: G = E * F  (outer=ni, mid=nl, inner=nj) ----
    movq 0(%rsp), %r8
    movq 24(%rsp), %r9
    movq 8(%rsp), %r10
    movq 144(%rsp), %r11
    movq 40(%rsp), %rbx
    movq 120(%rsp), %rcx
    MATMUL 3

    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size mm3, .-mm3
