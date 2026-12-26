.section .text
.globl mm3

.macro MATMUL rows, cols, inner, Aoff, Boff, Coff
    movq $0, %r8                          # i = 0
.L\@_outer:
    cmpq \rows, %r8
    jge .L\@_done_i

    # load pointers
    movq \Aoff(%rbp), %r10                # Abase
    movq \Boff(%rbp), %r11                # Bbase
    movq \Coff(%rbp), %r9                 # Cbase

    # C_row = Cbase + i*cols
    movq %r8, %rax
    imulq \cols, %rax
    leaq (%r9,%rax,8), %rdi               # rdi = C_row

    # zero C_row (length cols)
    movq \cols, %rcx
    xorl %eax, %eax
    rep stosq

    # recompute rdi = C_row
    movq %r8, %rax
    imulq \cols, %rax
    leaq (%r9,%rax,8), %rdi

    # A_row = Abase + i*inner
    movq %r8, %rax
    imulq \inner, %rax
    leaq (%r10,%rax,8), %r10              # r10 = A_row

    # k loop
    xorl %ecx, %ecx                       # k = 0
.L\@_kloop:
    cmpq \inner, %rcx
    jge .L\@_done_k

    # load A[i,k] and broadcast
    movsd (%r10,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # B_row = Bbase + k*cols
    movq %rcx, %rax
    imulq \cols, %rax
    leaq (%r11,%rax,8), %rdx              # rdx = B_row

    # j loop – vector part
    xorl %esi, %esi                       # j = 0
    movq \cols, %rax
    cmpq $4, %rax
    jl .L\@_tail

.L\@_vec:
    cmpq \cols, %rsi
    jge .L\@_tail
    vmovupd (%rdx,%rsi,8), %ymm1
    vmovupd (%rdi,%rsi,8), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%rdi,%rsi,8)
    addq $4, %rsi
    jmp .L\@_vec

.L\@_tail:
    cmpq \cols, %rsi
    jge .L\@_done_j

    movsd (%rdx,%rsi,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rdi,%rsi,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdi,%rsi,8)
    incq %rsi
    jmp .L\@_tail

.L\@_done_j:
    incq %rcx
    jmp .L\@_kloop

.L\@_done_k:
    incq %r8
    jmp .L\@_outer

.L\@_done_i:
.endm

mm3:
    pushq %rbp
    movq %rsp, %rbp
    subq $96, %rsp

    # save callee-saved registers
    movq %rbx, -8(%rbp)
    movq %r12, -16(%rbp)
    movq %r13, -24(%rbp)
    movq %r14, -32(%rbp)
    movq %r15, -40(%rbp)

    # store dimensions in callee-saved
    movq %rdi, %rbx      # ni
    movq %rsi, %r12      # nj
    movq %rdx, %r13      # nk
    movq %rcx, %r14      # nl
    movq %r8,  %r15      # nm

    # store pointer arguments
    movq %r9, -48(%rbp)        # E
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)       # A
    movq 24(%rbp), %rax
    movq %rax, -64(%rbp)       # B
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)       # F
    movq 40(%rbp), %rax
    movq %rax, -80(%rbp)       # C
    movq 48(%rbp), %rax
    movq %rax, -88(%rbp)       # D
    movq 56(%rbp), %rax
    movq %rax, -96(%rbp)       # G

    # E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    MATMUL %rbx, %r12, %r13, -56, -64, -48

    # F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    MATMUL %r12, %r14, %r15, -80, -88, -72

    # G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    MATMUL %rbx, %r14, %r12, -48, -72, -96

    # restore callee-saved registers
    movq -8(%rbp), %rbx
    movq -16(%rbp), %r12
    movq -24(%rbp), %r13
    movq -32(%rbp), %r14
    movq -40(%rbp), %r15

    addq $96, %rsp
    popq %rbp
    ret
