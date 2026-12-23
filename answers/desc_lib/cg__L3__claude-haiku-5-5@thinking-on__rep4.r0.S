# CG solver for the 3D 7-point Laplacian (x86-64, GNU as, AT&T syntax, System V ABI)
#
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# work layout (N = nx*ny*nz):
#   work[0..N)   r  (residual)
#   work[N..2N)  p  (search direction; also used as scratch copy of x)
#   work[2N..3N) Ap (A applied to p)

    .section .rodata
    .align 8
six:
    .double 6.0

    .text
    .globl cg
    .type cg, @function
cg:
    movq 8(%rsp), %rax              # work (7th argument, on the stack)
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $96, %rsp
    # locals:
    #   0 nx, 8 ny, 16 nz, 24 iters, 32 N, 40 si=ny*nz,
    #   48 flag, 56 rr, 64 alpha, 72 rrnew
    movq %rdi, 0(%rsp)
    movq %rsi, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %rcx, 24(%rsp)
    movq %r8, %rbx                  # b
    movq %r9, %rbp                  # x
    movq %rax, %r12                 # r = work
    movq %rsi, %rax
    imulq %rdx, %rax                # ny*nz
    movq %rax, 40(%rsp)
    imulq %rdi, %rax                # N = nx*ny*nz
    movq %rax, 32(%rsp)
    movq %rax, %r15                 # N
    leaq (%r12,%rax,8), %r13        # p  = work + N
    leaq (%r13,%rax,8), %r14        # Ap = work + 2N

    # p = copy of x (so that applying A to p yields A x)
    movq %rbp, %rsi
    movq %r13, %rdi
    movq %r15, %rcx
    rep movsq

    # Ap = A p (flag = 0 means: return to the initial-residual setup)
    movq $0, 48(%rsp)
    jmp applyA

# ---------------------------------------------------------------
# Initial residual: r = b - Ap, p = r, rr = r.r
# ---------------------------------------------------------------
after_init:
    xorpd %xmm1, %xmm1
    xorl %ecx, %ecx
i0:
    cmpq %r15, %rcx
    jae i0_done
    movsd (%rbx,%rcx,8), %xmm0      # b
    subsd (%r14,%rcx,8), %xmm0      # b - Ap
    movsd %xmm0, (%r12,%rcx,8)      # r = b - Ap
    movsd %xmm0, (%r13,%rcx,8)      # p = r
    movapd %xmm0, %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    incq %rcx
    jmp i0
i0_done:
    movsd %xmm1, 56(%rsp)           # rr

# ---------------------------------------------------------------
# Main iteration loop
# ---------------------------------------------------------------
loop_head:
    cmpq $0, 24(%rsp)
    jle finish
    movq $1, 48(%rsp)               # flag = 1: return to iteration body
    jmp applyA

after_iter:
    # pAp = p . Ap
    xorpd %xmm1, %xmm1
    xorl %ecx, %ecx
pa:
    cmpq %r15, %rcx
    jae pa_done
    movsd (%r13,%rcx,8), %xmm0
    mulsd (%r14,%rcx,8), %xmm0
    addsd %xmm0, %xmm1
    incq %rcx
    jmp pa
pa_done:
    # alpha = rr / pAp
    movsd 56(%rsp), %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, 64(%rsp)

    # x += alpha p ; r -= alpha Ap ; rrnew = r.r
    xorpd %xmm3, %xmm3
    xorl %ecx, %ecx
upd:
    cmpq %r15, %rcx
    jae upd_done
    movsd (%r13,%rcx,8), %xmm0      # p
    mulsd %xmm2, %xmm0              # alpha p
    addsd (%rbp,%rcx,8), %xmm0      # x + alpha p
    movsd %xmm0, (%rbp,%rcx,8)
    movsd (%r14,%rcx,8), %xmm0      # Ap
    mulsd %xmm2, %xmm0              # alpha Ap
    movsd (%r12,%rcx,8), %xmm4      # r
    subsd %xmm0, %xmm4              # r - alpha Ap
    movsd %xmm4, (%r12,%rcx,8)
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    incq %rcx
    jmp upd
upd_done:
    movsd %xmm3, 72(%rsp)           # rrnew

    # beta = rrnew / rr
    movsd 72(%rsp), %xmm5
    movsd 56(%rsp), %xmm4
    divsd %xmm4, %xmm5              # xmm5 = rrnew / rr

    # p = r + beta p
    xorl %ecx, %ecx
pup:
    cmpq %r15, %rcx
    jae pup_done
    movsd (%r13,%rcx,8), %xmm0      # p
    mulsd %xmm5, %xmm0              # beta p
    addsd (%r12,%rcx,8), %xmm0      # + r
    movsd %xmm0, (%r13,%rcx,8)
    incq %rcx
    jmp pup
pup_done:
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 56(%rsp)           # rr = rrnew
    decq 24(%rsp)                   # iters--
    jmp loop_head

finish:
    movsd 56(%rsp), %xmm0
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# ---------------------------------------------------------------
# applyA: Ap = A p
#   i in r8, j in r9, k in r10, linear idx in r11
#   neighbours outside the grid contribute zero
# ---------------------------------------------------------------
applyA:
    xorl %r8d, %r8d                 # i = 0
    xorl %r11d, %r11d               # idx = 0
a_i:
    cmpq 0(%rsp), %r8
    jae a_done
    xorl %r9d, %r9d                 # j = 0
a_j:
    cmpq 8(%rsp), %r9
    jae a_j_done
    xorl %r10d, %r10d               # k = 0
a_k:
    cmpq 16(%rsp), %r10
    jae a_k_done

    movsd (%r13,%r11,8), %xmm0
    mulsd six(%rip), %xmm0          # 6 u[idx]

    # k-1 neighbour
    testq %r10, %r10
    jz skip1
    subsd -8(%r13,%r11,8), %xmm0
skip1:
    # k+1 neighbour
    leaq 1(%r10), %rax
    cmpq 16(%rsp), %rax
    jae skip2
    subsd 8(%r13,%r11,8), %xmm0
skip2:
    # j-1 neighbour (idx - nz)
    testq %r9, %r9
    jz skip3
    movq 16(%rsp), %rax
    movq %r11, %rdx
    subq %rax, %rdx
    subsd (%r13,%rdx,8), %xmm0
skip3:
    # j+1 neighbour (idx + nz)
    leaq 1(%r9), %rax
    cmpq 8(%rsp), %rax
    jae skip4
    movq 16(%rsp), %rax
    leaq (%r11,%rax,1), %rdx
    subsd (%r13,%rdx,8), %xmm0
skip4:
    # i-1 neighbour (idx - ny*nz)
    testq %r8, %r8
    jz skip5
    movq 40(%rsp), %rax
    movq %r11, %rdx
    subq %rax, %rdx
    subsd (%r13,%rdx,8), %xmm0
skip5:
    # i+1 neighbour (idx + ny*nz)
    leaq 1(%r8), %rax
    cmpq 0(%rsp), %rax
    jae skip6
    movq 40(%rsp), %rax
    leaq (%r11,%rax,1), %rdx
    subsd (%r13,%rdx,8), %xmm0
skip6:
    movsd %xmm0, (%r14,%r11,8)

    incq %r11
    incq %r10
    jmp a_k
a_k_done:
    incq %r9
    jmp a_j
a_j_done:
    incq %r8
    jmp a_i
a_done:
    cmpq $0, 48(%rsp)
    je after_init
    jmp after_iter

    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
