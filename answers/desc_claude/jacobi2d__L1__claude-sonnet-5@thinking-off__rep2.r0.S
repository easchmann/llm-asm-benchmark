# void jacobi2d(long tsteps, long n, double *A, double *B)
# SysV AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B

.text
.globl jacobi2d
.type jacobi2d,@function

jacobi2d:
    # Save args
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp            # align stack (6 pushes already keep 16-align, add 8 for safety not needed but harmless)

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov %rdi, %r8            # r8 = tsteps
    mov %rsi, %r9            # r9 = n
    mov %rdx, %r10           # r10 = A
    mov %rcx, %r11           # r11 = B

    cmp $1, %r8
    jl .Ldone_all

    # n-2 must be >=1 for interior to exist; caller guarantees n>=3
    mov %r9, %r12
    sub $2, %r12              # r12 = n-2  (number of interior columns count helper)
    cmp $1, %r12
    jl .Ldone_all             # no interior points if n-2 < 1 (n<3), shouldn't happen

.Lstep_loop:
    cmp $0, %r8
    jle .Ldone_all

    # ---- Pass 1: compute B from A ----
    mov %r10, %rdx            # src = A
    mov %r11, %rcx            # dst = B
    call jacobi_pass

    # ---- Pass 2: compute A from B ----
    mov %r11, %rdx            # src = B
    mov %r10, %rcx            # dst = A
    call jacobi_pass

    dec %r8
    jmp .Lstep_loop

.Ldone_all:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

# jacobi_pass: internal helper, not exported
# Inputs: r9 = n, rdx = src, rcx = dst
# Computes for i in [1, n-2], j in [1, n-2]:
#   dst[i*n+j] = 0.2*(src[i*n+j] + src[i*n+j-1] + src[i*n+j+1] + src[(i+1)*n+j] + src[(i-1)*n+j])
# Clobbers: rax, rbx, rsi(not n here, reuse carefully), r13, r14, r15, rbp, xmm regs
# Note: must not clobber r8,r9,r10,r11 (needed by caller loop) or rdx/rcx args before use.
jacobi_pass:
    push %rdx
    push %rcx
    # local copies
    mov %r9, %r13              # r13 = n
    mov %r13, %r14
    sub $2, %r14                # r14 = n-2  (last interior index, loop i from 1 to n-2 inclusive)

    mov $1, %r15                 # r15 = i, starts at 1
    cmp %r15, %r14
    jl .Lpass_done

    movsd .Lconst_0_2(%rip), %xmm8   # xmm8 = 0.2 constant, broadcast later as needed

.Lrow_loop:
    # compute row base offsets
    mov %r15, %rax
    imul %r13, %rax             # rax = i*n
    mov %rax, %rbx              # rbx = i*n (elements)
    # addresses:
    # row i:   rdx + rbx*8
    # row i-1: rdx + (rbx - n)*8
    # row i+1: rdx + (rbx + n)*8
    lea (%rdx,%rbx,8), %rbp      # rbp = &src[i*n]  (will add j)
    mov %rbx, %rax
    sub %r13, %rax
    lea (%rdx,%rax,8), %r12      # r12 = &src[(i-1)*n]  -- careful: r12 used elsewhere? not after this point in outer, safe locally
    # Actually need another register for row i+1 base; use rax again computed fresh each use since we need 3 bases.
    # We'll just recompute addresses inside inner loop using index arithmetic instead of keeping all bases around,
    # to avoid register pressure. Use rsi for row i+1 base.
    mov %rbx, %rax
    add %r13, %rax
    lea (%rdx,%rax,8), %rsi      # rsi = &src[(i+1)*n]

    # dst row base
    lea (%rcx,%rbx,8), %rax
    mov %rax, %r9                # WARNING: r9 holds n for other rows! Need n for next iterations.
    # We must preserve n (r13 now holds it) so overwriting r9 is fine since r9(outer)=n is shadowed by r13 copy.
    # dst row base now in r9.

    mov $1, %rax                 # j = 1 (counter), reuse rax as loop counter now that addresses are set
    # Need n-2 limit for j; r14 already holds n-2 (reuse: careful, r14 also used as i limit, both equal n-2, fine, same value)
.Lcol_loop:
    cmp %rax, %r14
    jl .Lcol_done

    # compute element addresses using rbp (row i base), rax (j index)
    movsd (%rbp,%rax,8), %xmm0        # src[i][j]
    movsd -8(%rbp,%rax,8), %xmm1      # src[i][j-1]
    addsd %xmm1, %xmm0
    movsd 8(%rbp,%rax,8), %xmm1       # src[i][j+1]
    addsd %xmm1, %xmm0
    movsd (%rsi,%rax,8), %xmm1        # src[i+1][j]
    addsd %xmm1, %xmm0
    movsd (%r12,%rax,8), %xmm1        # src[i-1][j]
    addsd %xmm1, %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, (%r9,%rax,8)

    inc %rax
    jmp .Lcol_loop
.Lcol_done:

    inc %r15
    cmp %r15, %r14
    jge .Lrow_loop
.Lpass_done:
    pop %rcx
    pop %rdx
    ret

.section .rodata
.align 8
.Lconst_0_2:
    .double 0.2
