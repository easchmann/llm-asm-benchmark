# void jacobi2d(long tsteps, long n, double *A, double *B)
# SysV AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B

.text
.globl jacobi2d
.type jacobi2d,@function

jacobi2d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov %rdi, %r8            # r8 = tsteps (step counter)
    mov %rsi, %r9            # r9 = n
    mov %rdx, %r10           # r10 = A
    mov %rcx, %r11           # r11 = B

    cmp $1, %r8
    jl .Ldone_all

    # need n-2 >= 1 for interior to exist (n>=3 guaranteed by caller)
    mov %r9, %rax
    sub $2, %rax
    cmp $1, %rax
    jl .Ldone_all

    movsd .Lconst_0_2(%rip), %xmm8   # 0.2 constant kept in xmm8 across passes

.Lstep_loop:
    cmp $0, %r8
    jle .Ldone_all

    # ---- Pass 1: compute B from A ----
    mov %r10, %r12            # src = A
    mov %r11, %r13            # dst = B
    call .Ljacobi_pass

    # ---- Pass 2: compute A from B ----
    mov %r11, %r12            # src = B
    mov %r10, %r13            # dst = A
    call .Ljacobi_pass

    dec %r8
    jmp .Lstep_loop

.Ldone_all:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

# .Ljacobi_pass: internal helper
# Inputs: r9 = n, r12 = src, r13 = dst
# Computes for i in [1, n-2], j in [1, n-2]:
#   dst[i*n+j] = 0.2*(src[i*n+j] + src[i*n+j-1] + src[i*n+j+1] + src[(i+1)*n+j] + src[(i-1)*n+j])
# Must preserve: r8 (tsteps), r9 (n), r10 (A), r11 (B), xmm8 (0.2 const)
# May clobber: rax, rbx, rcx, rdx, rsi, rdi, rbp, r14, r15, xmm0-xmm7 (and r12,r13 used as inputs, restored? not needed since caller resets them each pass)
.Ljacobi_pass:
    push %r12
    push %r13

    mov %r9, %r14               # r14 = n
    mov %r14, %r15
    sub $2, %r15                 # r15 = n-2 (last interior index inclusive)

    mov $1, %rbx                 # rbx = i, starts at 1
    cmp %rbx, %r15
    jl .Lpass_done

.Lrow_loop:
    # compute row base offset (in elements): i*n
    mov %rbx, %rax
    imul %r14, %rax              # rax = i*n

    # row i base (src): rbp = &src[i*n]
    lea (%r12,%rax,8), %rbp

    # row i-1 base (src): rcx = &src[(i-1)*n]
    mov %rax, %rcx
    sub %r14, %rcx
    lea (%r12,%rcx,8), %rcx

    # row i+1 base (src): rsi = &src[(i+1)*n]
    mov %rax, %rsi
    add %r14, %rsi
    lea (%r12,%rsi,8), %rsi

    # dst row base: rdx = &dst[i*n]
    lea (%r13,%rax,8), %rdx

    mov $1, %rax                  # j = 1 (loop counter)
.Lcol_loop:
    cmp %rax, %r15
    jl .Lcol_done

    movsd (%rbp,%rax,8), %xmm0        # src[i][j]
    movsd -8(%rbp,%rax,8), %xmm1      # src[i][j-1]
    addsd %xmm1, %xmm0
    movsd 8(%rbp,%rax,8), %xmm1       # src[i][j+1]
    addsd %xmm1, %xmm0
    movsd (%rsi,%rax,8), %xmm1        # src[i+1][j]
    addsd %xmm1, %xmm0
    movsd (%rcx,%rax,8), %xmm1        # src[i-1][j]
    addsd %xmm1, %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, (%rdx,%rax,8)

    inc %rax
    jmp .Lcol_loop
.Lcol_done:

    inc %rbx
    cmp %rbx, %r15
    jge .Lrow_loop

.Lpass_done:
    pop %r13
    pop %r12
    ret

.section .rodata
.align 8
.Lconst_0_2:
    .double 0.2
