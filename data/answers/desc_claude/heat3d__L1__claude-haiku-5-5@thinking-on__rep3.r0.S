    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Performs 2*tsteps sweeps, alternating A->B and B->A, so the final
# result is in A. Interior points only are written; boundaries are untouched.
#
# Register usage:
#   rdi  src walker (center element)        rdx  dst walker
#   r8   src base                           r9   dst base (swapped each sweep)
#   r10  i counter   r11  j counter         rcx  k counter
#   r12  row stride bytes  (8n)             r13  plane stride bytes (8n^2)
#   rbx  -row stride                        rsi  -plane stride
#   r14  sweeps remaining                   r15  n-2
#   xmm14 = 0.125

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r14
    add  %r14, %r14              # r14 = 2*tsteps
    mov  %rdx, %r8               # src = A
    mov  %rcx, %r9               # dst = B

    mov  %rsi, %r12
    shl  $3, %r12                # r12 = 8n (row stride)
    mov  %r12, %r13
    imul %rsi, %r13              # r13 = 8n^2 (plane stride)
    lea  -2(%rsi), %r15          # r15 = n-2

    mov  %r12, %rbx
    neg  %rbx                    # rbx = -row stride
    mov  %r13, %rsi
    neg  %rsi                    # rsi = -plane stride

    movabs $0x3FC0000000000000, %rax   # 0.125
    movq %rax, %xmm14

    test %r14, %r14
    jz   .Ldone

.Lsweep:
    # walkers start at (1,1,1): offset = 8n^2 + 8n + 8
    lea  8(%r12,%r13), %rax
    lea  (%r8,%rax), %rdi
    lea  (%r9,%rax), %rdx
    mov  %r15, %r10              # i count = n-2

.Li:
    mov  %r15, %r11              # j count = n-2

.Lj:
    mov  %r15, %rcx              # k count = n-2

.Lk:
    movsd   (%rdi), %xmm0        # c = A[i][j][k]
    movapd  %xmm0, %xmm7
    addsd   %xmm0, %xmm7         # xmm7 = 2c

    # i-direction term
    movsd   (%rdi,%r13), %xmm1   # A[i+1][j][k]
    subsd   %xmm7, %xmm1
    addsd   (%rdi,%rsi), %xmm1   # + A[i-1][j][k]
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0

    # j-direction term
    movsd   (%rdi,%r12), %xmm1   # A[i][j+1][k]
    subsd   %xmm7, %xmm1
    addsd   (%rdi,%rbx), %xmm1   # + A[i][j-1][k]
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0

    # k-direction term
    movsd   8(%rdi), %xmm1       # A[i][j][k+1]
    subsd   %xmm7, %xmm1
    addsd   -8(%rdi), %xmm1      # + A[i][j][k-1]
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0

    movsd   %xmm0, (%rdx)        # B[i][j][k] = result

    add  $8, %rdi
    add  $8, %rdx
    dec  %rcx
    jnz  .Lk

    # walker is at (i,j,n-1); advance to (i,j+1,1)
    add  $16, %rdi
    add  $16, %rdx
    dec  %r11
    jnz  .Lj

    # walker is at (i,n-1,1); advance to (i+1,1,1)
    lea  (%rdi,%r12,2), %rdi
    lea  (%rdx,%r12,2), %rdx
    dec  %r10
    jnz  .Li

    xchg %r8, %r9                # swap src and dst roles
    dec  %r14
    jnz  .Lsweep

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
