# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Repeat tsteps times:
#   B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i-1][j]+A[i+1][j])  for 1<=i,j<=n-2
#   A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i-1][j]+B[i+1][j])  for 1<=i,j<=n-2
#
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
    cmp $1, %rsi
    jle .Ldone_all

    mov %rsi, %r15          # r15 = n
    mov %rdx, %r13          # r13 = A
    mov %rcx, %r14          # r14 = B
    mov %rdi, %r12          # r12 = tsteps counter

    lea -2(%r15), %rbx      # rbx = n-2 (number of interior rows/cols count helper)
    cmp $1, %rbx
    jl .Ldone_all           # n-2 < 1 means no interior (shouldn't happen since n>=3)

    vmovsd .Lconst_02(%rip), %xmm15   # xmm15 = 0.2 scalar
    vbroadcastsd .Lconst_02(%rip), %ymm14  # ymm14 = 0.2 broadcast

test_loop:
    cmp $0, %r12
    jle .Ldone_all

    # ---- Pass 1: A -> B ----
    mov %r13, %rbp           # rbp = src = A
    mov %r14, %r8            # r8  = dst = B
    call .Lsweep

    # ---- Pass 2: B -> A ----
    mov %r14, %rbp           # src = B
    mov %r13, %r8            # dst = A
    call .Lsweep

    dec %r12
    jmp test_loop

.Ldone_all:
    pop %r15
    pop %r14
    pop %r13
    pop %rbp
    pop %rbx
    ret

# ---------------------------------------------------------
# .Lsweep: performs one jacobi sweep from src (rbp) to dst (r8)
# Uses: r15 = n, rbp = src ptr, r8 = dst ptr
# Clobbers: rax, rcx, rdx, rsi, rdi, r9, r10, r11, ymm/xmm regs
# n is in r15. Must preserve r12 (counter), r13 (A), r14 (B), rbx, r15
.Lsweep:
    push %r9
    push %r10
    push %r11
    push %rax
    push %rcx
    push %rdx
    push %rsi
    push %rdi

    mov $1, %r9              # r9 = i, starts at 1
    lea -1(%r15), %r10       # r10 = n-1 (exclusive upper bound for i)

.Lrow_loop:
    cmp %r10, %r9
    jge .Lsweep_done

    # row pointers
    mov %r9, %rax
    imul %r15, %rax           # rax = i*n
    lea (%rbp, %rax, 8), %rsi # rsi = &src[i*n]        (current row)
    lea (%r8, %rax, 8), %rdi  # rdi = &dst[i*n]        (current row, dst)

    mov %rsi, %rdx
    sub %r15, %rdx
    shl $3, %r15               # temporarily n*8 not needed; revert below
    # NOTE: avoid corrupting r15; compute properly below instead.
    shr $3, %r15

    # recompute row-above and row-below pointers cleanly
    lea (%rbp, %rax, 8), %rsi      # current row src
    mov %rax, %rcx
    sub %r15, %rcx                 # (i-1)*n
    lea (%rbp, %rcx, 8), %rdx       # row above src
    mov %rax, %rcx
    add %r15, %rcx                 # (i+1)*n
    lea (%rbp, %rcx, 8), %rcx       # row below src  (rcx = up row ptr... fix naming)
    # rdx = src row i-1 ; rcx = src row i+1 ; rsi = src row i ; rdi = dst row i

    mov $1, %r11              # j = 1
    lea -1(%r15), %rax         # rax = n-1 (exclusive upper bound for j)

.Lcol_loop_vec:
    # process 4 doubles at a time while possible: need j+4 <= n-1 i.e. j <= n-5
    mov %rax, %r9              # reuse r9 as temp bound check (we'll restore row index after)
    sub $4, %r9
    cmp %r9, %r11
    jg .Lcol_loop_scalar_setup

    # load center, left, right, up, down (4 doubles)
    vmovupd (%rsi, %r11, 8), %ymm0        # center
    vmovupd -8(%rsi, %r11, 8), %ymm1      # left
    vmovupd 8(%rsi, %r11, 8), %ymm2       # right
    vmovupd (%rdx, %r11, 8), %ymm3        # up
    vmovupd (%rcx, %r11, 8), %ymm4        # down

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm14, %ymm0, %ymm0

    vmovupd %ymm0, (%rdi, %r11, 8)

    add $4, %r11
    jmp .Lcol_loop_vec

.Lcol_loop_scalar_setup:
    jmp .Lcol_loop_scalar

.Lcol_loop_scalar:
    cmp %rax, %r11
    jge .Lrow_next

    vmovsd (%rsi, %r11, 8), %xmm0       # center
    vmovsd -8(%rsi, %r11, 8), %xmm1     # left
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%rsi, %r11, 8), %xmm1      # right
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%rdx, %r11, 8), %xmm1       # up
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%rcx, %r11, 8), %xmm1       # down
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0

    vmovsd %xmm0, (%rdi, %r11, 8)

    inc %r11
    jmp .Lcol_loop_scalar

.Lrow_next:
    inc %r9
    jmp .Lrow_loop_restore

.Lrow_loop_restore:
    jmp .Lrow_loop

.Lsweep_done:
    pop %rdi
    pop %rsi
    pop %rdx
    pop %rcx
    pop %rax
    pop %r11
    pop %r10
    pop %r9
    ret

.section .rodata
.align 8
.Lconst_02:
    .double 0.2
