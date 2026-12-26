# heat3d: 3D 7-point heat stencil, SSE2, GNU as, AT&T syntax, x86-64 SysV
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Each timestep is two sweeps (A->B, then B->A). The loop runs 2*tsteps
# sweeps and swaps the source/destination base pointers after each one.
# The k dimension is vectorized two doubles at a time (SSE2). The
# floating-point operations are performed in the same left-to-right order
# as the reference expression, so the results match it bit for bit.
#
# Register map:
#   rdx = src base, rcx = dst base (swapped each sweep)
#   rax = src pointer at (i,j,k), rdi = dst pointer at (i,j,k)
#   r9  = S = 8*n        (byte stride in j)
#   r10 = P = 8*n*n      (byte stride in i)
#   r15 = -S, r14 = -P
#   r8  = n-1 (exclusive upper bound for i, j, k)
#   rbx = i, rbp = j, r13 = k, r11 = sweeps remaining
#   xmm14 = {0.125, 0.125}

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    lea  (%rdi,%rdi), %r11        # r11 = 2*tsteps sweeps
    mov  %rsi, %r8
    dec  %r8                      # r8 = n-1
    mov  %rsi, %r9
    shl  $3, %r9                  # r9 = S = 8n
    mov  %r9, %r10
    imul %rsi, %r10               # r10 = P = 8n^2
    mov  %r10, %r14
    neg  %r14                     # r14 = -P
    mov  %r9, %r15
    neg  %r15                     # r15 = -S

    movabs $0x3FC0000000000000, %rax   # 0.125
    movq   %rax, %xmm14
    unpcklpd %xmm14, %xmm14            # broadcast to both lanes

.Lpass:
    test %r11, %r11
    jz   .Ldone

    mov  $1, %rbx                 # i = 1
.Li:
    cmp  %r8, %rbx
    jge  .Lidone

    mov  $1, %rbp                 # j = 1
.Lj:
    cmp  %r8, %rbp
    jge  .Ljdone

    mov  %rbx, %r12
    imul %r10, %r12               # i*P
    mov  %rbp, %rsi
    imul %r9, %rsi                # j*S
    add  %rsi, %r12               # byte offset of (i,j,0)
    lea  8(%rdx,%r12), %rax       # src -> (i,j,1)
    lea  8(%rcx,%r12), %rdi       # dst -> (i,j,1)
    mov  $1, %r13                 # k = 1

    # ---- vector loop: process k and k+1 ----
.Lkv:
    lea  2(%r13), %r12
    cmp  %r8, %r12                # need k+2 <= n-1
    jg   .Lkt

    movupd (%rax), %xmm0          # Ac
    movapd %xmm0, %xmm1
    addpd  %xmm0, %xmm1           # xmm1 = 2*Ac

    # i-direction: (A[i+1] - 2Ac) + A[i-1]
    movupd (%rax,%r10), %xmm2
    subpd  %xmm1, %xmm2
    movupd (%rax,%r14), %xmm4
    addpd  %xmm4, %xmm2
    mulpd  %xmm14, %xmm2          # 0.125*x
    movapd %xmm0, %xmm3
    addpd  %xmm2, %xmm3           # Ac + 0.125*x

    # j-direction: (A[j+1] - 2Ac) + A[j-1]
    movupd (%rax,%r9), %xmm2
    subpd  %xmm1, %xmm2
    movupd (%rax,%r15), %xmm4
    addpd  %xmm4, %xmm2
    mulpd  %xmm14, %xmm2
    addpd  %xmm2, %xmm3           # += 0.125*y

    # k-direction: (A[k+1] - 2Ac) + A[k-1]
    movupd 8(%rax), %xmm2
    subpd  %xmm1, %xmm2
    movupd -8(%rax), %xmm4
    addpd  %xmm4, %xmm2
    mulpd  %xmm14, %xmm2
    addpd  %xmm2, %xmm3           # += 0.125*z

    movupd %xmm3, (%rdi)

    add  $2, %r13
    add  $16, %rax
    add  $16, %rdi
    jmp  .Lkv

    # ---- scalar tail: at most one k left ----
.Lkt:
    cmp  %r8, %r13
    jge  .Lkd

    movsd  (%rax), %xmm0
    movapd %xmm0, %xmm1
    addsd  %xmm0, %xmm1           # 2*Ac

    movsd  (%rax,%r10), %xmm2
    subsd  %xmm1, %xmm2
    addsd  (%rax,%r14), %xmm2
    mulsd  %xmm14, %xmm2
    movapd %xmm0, %xmm3
    addsd  %xmm2, %xmm3

    movsd  (%rax,%r9), %xmm2
    subsd  %xmm1, %xmm2
    addsd  (%rax,%r15), %xmm2
    mulsd  %xmm14, %xmm2
    addsd  %xmm2, %xmm3

    movsd  8(%rax), %xmm2
    subsd  %xmm1, %xmm2
    addsd  -8(%rax), %xmm2
    mulsd  %xmm14, %xmm2
    addsd  %xmm2, %xmm3

    movsd  %xmm3, (%rdi)

.Lkd:
    inc  %rbp
    jmp  .Lj

.Ljdone:
    inc  %rbx
    jmp  .Li

.Lidone:
    xchg %rdx, %rcx               # swap src and dst for next sweep
    dec  %r11
    jmp  .Lpass

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
