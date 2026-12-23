# heat3d.S - 3D heat stencil, x86-64 SysV, GNU as (AT&T syntax)
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Each half-step is one sweep: dst(interior) <- stencil(src).
# Sweeps alternate between B<-A and A<-B by swapping the dst/src
# base pointers, giving 2*tsteps sweeps in total.
# The inner k-loop is SSE2 packed (2 doubles per iteration) with a
# scalar tail. Each lane uses the same operation order as the C
# expression, so results match it bit for bit (assuming no FMA
# contraction in the reference).

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .text
    .globl heat3d
    .type  heat3d, @function

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Map arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    mov  %rdx, %r10          # r10 = A
    mov  %rcx, %r11          # r11 = B
    mov  %rdi, %rax          # rax = tsteps
    mov  %rsi, %rdx          # rdx = n
    lea  (%rax,%rax), %rcx   # rcx = 2*tsteps (number of sweeps)
    mov  %r11, %rdi          # rdi = dst = B   (first sweep: B <- A)
    mov  %r10, %rsi          # rsi = src = A

    lea  (,%rdx,8), %r13     # r13 = row stride  r = 8n
    mov  %rdx, %r15
    imul %rdx, %r15
    shl  $3, %r15            # r15 = plane stride p = 8n^2
    mov  %r13, %r14
    neg  %r14                # r14 = -r
    mov  %r15, %rbp
    neg  %rbp                # rbp = -p

    movsd    .LC0(%rip), %xmm8
    unpcklpd %xmm8, %xmm8    # xmm8 = {0.125, 0.125}

    test %rcx, %rcx
    jz   .Ldone

.Lsweep:
    mov  $1, %r8             # i = 1
.Li_loop:
    lea  -1(%rdx), %rax
    cmp  %rax, %r8
    jge  .Li_done

    mov  $1, %r9             # j = 1
.Lj_loop:
    lea  -1(%rdx), %rax
    cmp  %rax, %r9
    jge  .Lj_done

    # rbx = (i*n + j) * 8n  (byte offset of element (i,j,0))
    mov  %r8, %rbx
    imul %r15, %rbx          # i*p
    mov  %r9, %rax
    imul %r13, %rax          # j*r
    add  %rax, %rbx

    lea  8(%rsi,%rbx), %r10  # c = &src[i][j][1]
    lea  8(%rdi,%rbx), %r11  # d = &dst[i][j][1]
    lea  -1(%rdx), %rax
    lea  (%rsi,%rbx), %r12
    lea  (%r12,%rax,8), %r12 # r12 = &src[i][j][n-1]  (exclusive end)

    # ---- packed loop: two k values per iteration ----
.Lk2:
    lea  16(%r10), %rax
    cmp  %r12, %rax
    ja   .Lktail

    movupd (%r10), %xmm0             # c0  = A[k], A[k+1]
    movapd %xmm0, %xmm2
    addpd  %xmm0, %xmm2              # xmm2 = 2*c0

    # term1 = 0.125 * ((ip - 2c0) + im)
    movupd (%r10,%r15), %xmm1        # ip (i+1)
    subpd  %xmm2, %xmm1
    movupd (%r10,%rbp), %xmm3        # im (i-1)
    addpd  %xmm3, %xmm1
    mulpd  %xmm8, %xmm1

    # term2 = 0.125 * ((jp - 2c0) + jm)
    movupd (%r10,%r13), %xmm3        # jp (j+1)
    subpd  %xmm2, %xmm3
    movupd (%r10,%r14), %xmm4        # jm (j-1)
    addpd  %xmm4, %xmm3
    mulpd  %xmm8, %xmm3
    addpd  %xmm3, %xmm1              # term1 + term2

    # term3 = 0.125 * ((kp - 2c0) + km)
    movupd 8(%r10), %xmm3            # kp (k+1)
    subpd  %xmm2, %xmm3
    movupd -8(%r10), %xmm4           # km (k-1)
    addpd  %xmm4, %xmm3
    mulpd  %xmm8, %xmm3
    addpd  %xmm3, %xmm1              # (term1 + term2) + term3

    addpd  %xmm0, %xmm1              # ... + c0
    movupd %xmm1, (%r11)

    add  $16, %r10
    add  $16, %r11
    jmp  .Lk2

    # ---- scalar tail: at most one remaining k ----
.Lktail:
    cmp  %r12, %r10
    jae  .Lj_next

    movsd  (%r10), %xmm0
    movapd %xmm0, %xmm2
    addsd  %xmm0, %xmm2              # 2*c0

    movsd  (%r10,%r15), %xmm1
    subsd  %xmm2, %xmm1
    movsd  (%r10,%rbp), %xmm3
    addsd  %xmm3, %xmm1
    mulsd  %xmm8, %xmm1

    movsd  (%r10,%r13), %xmm3
    subsd  %xmm2, %xmm3
    movsd  (%r10,%r14), %xmm4
    addsd  %xmm4, %xmm3
    mulsd  %xmm8, %xmm3
    addsd  %xmm3, %xmm1

    movsd  8(%r10), %xmm3
    subsd  %xmm2, %xmm3
    movsd  -8(%r10), %xmm4
    addsd  %xmm4, %xmm3
    mulsd  %xmm8, %xmm3
    addsd  %xmm3, %xmm1

    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%r11)

.Lj_next:
    inc  %r9
    jmp  .Lj_loop

.Lj_done:
    inc  %r8
    jmp  .Li_loop

.Li_done:
    xchg %rdi, %rsi          # swap dst/src for the next sweep
    dec  %rcx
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

    .section .note.GNU-stack,"",@progbits
