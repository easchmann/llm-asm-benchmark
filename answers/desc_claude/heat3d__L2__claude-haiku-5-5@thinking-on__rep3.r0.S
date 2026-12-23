# heat3d: explicit 3-D heat stencil, SSE2, System V AMD64, GNU as (AT&T)
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Each time step is two sweeps: A->B, then B->A. Sweeps alternate
# by swapping the source and destination base pointers (r9, r10).
# Only interior points 1..n-2 are written. The k-loop runs two
# doubles at a time with SSE2 and falls back to scalar for the tail.
#
# Register map (callee-saved registers are preserved with push/pop):
#   r8  = remaining sweeps (2*tsteps)
#   r9  = source base      r10 = destination base
#   r11 = -(n*n*8)  plane stride (negated, used as index)
#   r12 =  n*n*8    plane stride
#   r13 =  n*8      row stride
#   rbp = -(n*8)    row stride (negated, used as index)
#   rbx = n-1       loop bound (exclusive)
#   r14 = i, r15 = j
#   rsi = source pointer at (i,j,k)   rdi = destination pointer
#   rcx = k
#   xmm14 = 0.125 broadcast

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

    test %rdi, %rdi
    jle .Ldone

    lea  (%rdi,%rdi), %r8        # number of sweeps = 2*tsteps
    mov  %rdx, %r9               # source = A
    mov  %rcx, %r10              # destination = B

    lea  -1(%rsi), %rbx          # rbx = n-1

    mov  %rsi, %r13
    shl  $3, %r13                # row stride = n*8
    mov  %r13, %rbp
    neg  %rbp                    # -row stride

    mov  %rsi, %r12
    imul %rsi, %r12             # n*n
    shl  $3, %r12                # plane stride = n*n*8
    mov  %r12, %r11
    neg  %r11                    # -plane stride

    movupd .Leighth(%rip), %xmm14

.Lsweep:
    mov  $1, %r14                # i = 1
.Li_loop:
    mov  $1, %r15                # j = 1
.Lj_loop:
    # rsi = &src[i][j][1], rdi = &dst[i][j][1]
    mov  %r14, %rax
    imul %r12, %rax              # i * plane
    mov  %r15, %rdx
    imul %r13, %rdx              # j * row
    add  %rdx, %rax
    lea  8(%r9,%rax), %rsi
    lea  8(%r10,%rax), %rdi

    mov  $1, %rcx                # k = 1

    # ---- vector loop: two k values per iteration (k, k+1), requires k+1 < n-1
.Lkv:
    lea  1(%rcx), %rax
    cmp  %rbx, %rax
    jge  .Lkt

    movupd (%rsi), %xmm0         # c   = A[i][j][k..k+1]
    movupd -8(%rsi), %xmm1       # kL  = A[i][j][k-1..]
    movupd 8(%rsi), %xmm2        # kR  = A[i][j][k+1..]
    movupd (%rsi,%r13), %xmm3    # jp  = A[i][j+1][k..]
    movupd (%rsi,%rbp), %xmm4    # jm  = A[i][j-1][k..]
    movupd (%rsi,%r12), %xmm5    # ip  = A[i+1][j][k..]
    movupd (%rsi,%r11), %xmm6    # im  = A[i-1][j][k..]

    movapd %xmm0, %xmm7
    addpd  %xmm0, %xmm7          # 2c
    movapd %xmm5, %xmm8
    subpd  %xmm7, %xmm8
    addpd  %xmm6, %xmm8          # Di = (ip - 2c) + im
    movapd %xmm3, %xmm9
    subpd  %xmm7, %xmm9
    addpd  %xmm4, %xmm9          # Dj = (jp - 2c) + jm
    movapd %xmm2, %xmm10
    subpd  %xmm7, %xmm10
    addpd  %xmm1, %xmm10         # Dk = (kR - 2c) + kL

    addpd  %xmm9, %xmm8          # Di + Dj
    addpd  %xmm10, %xmm8         # + Dk
    mulpd  %xmm14, %xmm8         # 0.125 * sum
    addpd  %xmm0, %xmm8          # c + 0.125*sum
    movupd %xmm8, (%rdi)

    add  $16, %rsi
    add  $16, %rdi
    add  $2, %rcx
    jmp  .Lkv

    # ---- scalar tail
.Lkt:
    cmp  %rbx, %rcx
    jge  .Lkend

    movsd (%rsi), %xmm0
    movsd -8(%rsi), %xmm1
    movsd 8(%rsi), %xmm2
    movsd (%rsi,%r13), %xmm3
    movsd (%rsi,%rbp), %xmm4
    movsd (%rsi,%r12), %xmm5
    movsd (%rsi,%r11), %xmm6

    movapd %xmm0, %xmm7
    addsd  %xmm0, %xmm7
    movapd %xmm5, %xmm8
    subsd  %xmm7, %xmm8
    addsd  %xmm6, %xmm8
    movapd %xmm3, %xmm9
    subsd  %xmm7, %xmm9
    addsd  %xmm4, %xmm9
    movapd %xmm2, %xmm10
    subsd  %xmm7, %xmm10
    addsd  %xmm1, %xmm10

    addsd  %xmm9, %xmm8
    addsd  %xmm10, %xmm8
    mulsd  %xmm14, %xmm8
    addsd  %xmm0, %xmm8
    movsd  %xmm8, (%rdi)

    add  $8, %rsi
    add  $8, %rdi
    inc  %rcx
    jmp  .Lkt

.Lkend:
    inc  %r15
    cmp  %rbx, %r15
    jl   .Lj_loop

    inc  %r14
    cmp  %rbx, %r14
    jl   .Li_loop

    # sweep finished: destination becomes the next source
    xchg %r9, %r10
    dec  %r8
    jnz  .Lsweep

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 16
.Leighth:
    .double 0.125, 0.125

    .section .note.GNU-stack,"",@progbits
