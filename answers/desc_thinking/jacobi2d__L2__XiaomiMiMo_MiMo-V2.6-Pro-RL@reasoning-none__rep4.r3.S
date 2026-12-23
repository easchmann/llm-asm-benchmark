.globl jacobi2d
.text
# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B
jacobi2d:
    cmp $3, %rsi
    jl .Lend
    test %rdi, %rdi
    jle .Lend

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx               # rbx = tsteps
    mov %rsi, %r15               # r15 = n
    mov %rdx, %r12               # r12 = A
    mov %rcx, %r13               # r13 = B

    # stride = 8*n (in bytes)
    mov %r15, %rbp
    shl $3, %rbp

    movq .L0f(%rip), %xmm5
    movddup %xmm5, %xmm5         # xmm5 = [0.2, 0.2]

.Ltstep:
    mov %r12, %r8
    mov %r13, %r9
    call .Lpass

    mov %r13, %r8
    mov %r12, %r9
    call .Lpass

    dec %rbx
    jg .Ltstep

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
.Lend:
    ret

# r8 = src base, r9 = dst base
# Preserves all callee-saved registers.
.Lpass:
    # Column count (interior columns), n-2
    mov %r15, %rcx
    sub $2, %rcx                 # rcx = n-2
    test %rcx, %rcx
    jle .Lpass_done

    # Chunks of 4 (vector part) and remainder (scalar)
    mov %rcx, %rax
    shr $2, %rax                 # rax = (n-2)/4
    and $3, %ecx                 # ecx = (n-2)%4

    # Row pointers
    mov %r8, %r10
    add %rbp, %r10               # r10 = mid row (row 1) col 0
    mov %r10, %r11
    sub %rbp, %r11               # r11 = top row (row 0) col 0
    mov %r10, %r12
    add %rbp, %r12               # r12 = bot row (row 2) col 0

    # DST write pointer starts at (row 1, col 1)
    mov %r9, %r13
    add %rbp, %r13
    add $8, %r13

    # Inner fixed offsets (constant!). These are needed because we need
    # to also access src columns that are one 'to the left' of the current
    # base.  Use base + 8 for the mid element window.
    # We'll just walk all pointers one element at a time and accumulate.

    # We re-derive col counter each inner loop.

    # ======= pass 1: horizontal helpers done inline =======

    # For each row i in [1 .. n-2]:
    #   For each col j in [1 .. n-2]:
    #     B[i,j] = (A[i,j] + A[i,j-1] + A[i,j+1] + A[i-1,j] + A[i+1,j]) * 0.2

    mov %r15, %rdx
    sub $2, %rdx                 # rdx = row count = n-2

.Lpass_row:
    # For symmetry with variable registers, re-init col counters fresh.
    # r11 = top row ptr (col 0)
    # r10 = mid row ptr (col 0)
    # r12 = bot row ptr (col 0)
    # r13 = dst write ptr (col 1)

    # Per-row col counter
    mov %r15, %rsi
    sub $2, %rsi                 # rsi = n-2

    # rdi = vector chunk counter, computed once per row
    mov %rsi, %rdi
    shr $2, %rdi

    test %rdi, %rdi
    jz .Lpass_scalar_only

.Lpass_vloop:
    # r11 = top (col 0 ptr)
    # r10 = mid (col 0 ptr)
    # r12 = bot (col 0 ptr)

    # Compute top horiz sums, 4 outputs (cols 1,2,3,4)
    movupd 0(%r11), %xmm0        # <t0,t1>
    movupd 8(%r11), %xmm1        # <t1,t2>
    addpd %xmm1, %xmm0           # <t0+t1, t1+t2>
    movupd 16(%r11), %xmm1       # <t2,t3>
    addpd %xmm1, %xmm0           # <t0+t1+t2, t1+t2+t3> : for cols 1,2

    movupd 16(%r11), %xmm1       # <t2,t3>
    movupd 24(%r11), %xmm2       # <t3,t4>
    addpd %xmm2, %xmm1
    movupd 32(%r11), %xmm2       # <t4,t5>
    addpd %xmm2, %xmm1           # <t2+t3+t4, t3+t4+t5> : for cols 3,4

    # xmm0 = <top c1,c2>, xmm1 = <top c3,c4>

    # Mid row
    movupd 0(%r10), %xmm3
    movupd 8(%r10), %xmm4
    addpd %xmm4, %xmm3
    movupd 16(%r10), %xmm4
    addpd %xmm4, %xmm3           # <m0+m1+m2, m1+m2+m3>
    addpd %xmm3, %xmm0

    movupd 16(%r10), %xmm3
    movupd 24(%r10), %xmm4
    addpd %xmm4, %xmm3
    movupd 32(%r10), %xmm4
    addpd %xmm4, %xmm3
    addpd %xmm3, %xmm1

    # Bot row
    movupd 0(%r12), %xmm3
    movupd 8(%r12), %xmm4
    addpd %xmm4, %xmm3
    movupd 16(%r12), %xmm4
    addpd %xmm4, %xmm3
    addpd %xmm3, %xmm0

    movupd 16(%r12), %xmm3
    movupd 24(%r12), %xmm4
    addpd %xmm4, %xmm3
    movupd 32(%r12), %xmm4
    addpd %xmm4, %xmm3
    addpd %xmm3, %xmm1

    mulpd %xmm5, %xmm0
    mulpd %xmm5, %xmm1

    movupd %xmm0, 0(%r13)
    movupd %xmm1, 16(%r13)

    add $32, %r11
    add $32, %r10
    add $32, %r12
    add $32, %r13

    dec %rdi
    jg .Lpass_vloop

.Lpass_scalar_only:
    # Any remaining 1..3 columns?
    mov %r15, %rcx
    sub $2, %rcx
    and $3, %ecx
    jz .Lpass_row_end

.Lpass_sloop:
    movsd 0(%r11), %xmm0
    addsd 8(%r11), %xmm0
    addsd 16(%r11), %xmm0

    addsd 0(%r10), %xmm0
    addsd 8(%r10), %xmm0
    addsd 16(%r10), %xmm0

    addsd 0(%r12), %xmm0
    addsd 8(%r12), %xmm0
    addsd 16(%r12), %xmm0

    mulsd %xmm5, %xmm0
    movsd %xmm0, 0(%r13)

    add $8, %r11
    add $8, %r10
    add $8, %r12
    add $8, %r13

    dec %ecx
    jg .Lpass_sloop

.Lpass_row_end:
    add %rbp, %r11
    add %rbp, %r10
    add %rbp, %r12
    add %rbp, %r13

    dec %edx
    jg .Lpass_row

.Lpass_done:
    ret

.section .rodata
.L0f:
    .double 0.2
