# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Repeat tsteps times:
#   B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i-1][j]+A[i+1][j]) for interior
#   A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i-1][j]+B[i+1][j]) for interior
#
# GNU as, AT&T syntax, SysV x86-64 ABI.

    .text
    .globl jacobi2d
    .type jacobi2d,@function

jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r15      # n
    cmpq    $3, %r15
    jl      .Ldone

    movq    %rdx, %r13      # A
    movq    %rcx, %r14      # B
    movq    %rdi, %r12      # tsteps

    vmovsd  .Lconst_02(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    movq    %r15, %rbx      # n
    leaq    -1(%rbx), %rbp  # n-1

.Lstep_loop:
    testq   %r12, %r12
    jle     .Ldone

    movq    %r13, %rdi
    movq    %r14, %rsi
    call    .Ljacobi_sweep

    movq    %r14, %rdi
    movq    %r13, %rsi
    call    .Ljacobi_sweep

    decq    %r12
    jmp     .Lstep_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# ---------------------------------------------------------------
# .Ljacobi_sweep: dst[i][j] = 0.2*(src[i][j]+src[i][j-1]+src[i][j+1]
#                                  +src[i-1][j]+src[i+1][j])
# for 1 <= i,j <= n-2
#
# Inputs: rdi = src, rsi = dst, rbx = n, rbp = n-1, ymm15 = 0.2 (preserved)
# Must preserve: rbx, rbp, r12, r13, r14, r15 (caller's locals)
# Local-only use (freely clobbered, saved/restored here): rax, rcx, rdx,
#   r8, r9, r10, r11, and the incoming rdi/rsi.
# The row index i is kept on the stack across the inner column loop,
# since all of r8..r11 are needed as column-loop scratch registers.
# ---------------------------------------------------------------
.Ljacobi_sweep:
    pushq   %rdi
    pushq   %rsi
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    pushq   %rax
    pushq   %rcx
    pushq   %rdx
    subq    $8, %rsp        # stack slot for i, keeps 16-byte alignment pattern irrelevant (no calls made)

    movq    %rbx, %r11
    shlq    $3, %r11                 # r11 = n*8 (row stride in bytes)

    movq    $1, %rax
    movq    %rax, (%rsp)             # i = 1, stored on stack

.Lrow_loop:
    movq    (%rsp), %rax             # rax = i
    cmpq    %rbp, %rax               # while i < n-1
    jge     .Lrow_done

    movq    %rax, %r9
    imulq   %rbx, %r9                # r9 = i*n
    leaq    (%rdi,%r9,8), %r10       # r10 = &src[i*n]      (cur row)
    leaq    (%rsi,%r9,8), %rax       # rax = &dst[i*n]      (dst row)
    movq    %r10, %rcx
    subq    %r11, %rcx               # rcx = &src[(i-1)*n]  (up row)
    movq    %r10, %rdx
    addq    %r11, %rdx               # rdx = &src[(i+1)*n]  (down row)

    movq    $1, %r9                  # j = 1
.Lcol_loop:
    cmpq    %rbp, %r9
    jge     .Lcol_done

    leaq    4(%r9), %r8
    cmpq    %rbp, %r8                # if j+4 > n-1 -> scalar path
    jg      .Lcol_scalar

    vmovupd  (%r10,%r9,8), %ymm0        # center
    leaq    -1(%r9), %r8
    vmovupd  (%r10,%r8,8), %ymm1        # left
    leaq    1(%r9), %r8
    vmovupd  (%r10,%r8,8), %ymm2        # right
    vmovupd  (%rcx,%r9,8), %ymm3        # up
    vmovupd  (%rdx,%r9,8), %ymm4        # down

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%rax,%r9,8)

    addq    $4, %r9
    jmp     .Lcol_loop

.Lcol_scalar:
    vmovsd  (%r10,%r9,8), %xmm0
    leaq    -1(%r9), %r8
    vmovsd  (%r10,%r8,8), %xmm1
    leaq    1(%r9), %r8
    vmovsd  (%r10,%r8,8), %xmm2
    vmovsd  (%rcx,%r9,8), %xmm3
    vmovsd  (%rdx,%r9,8), %xmm4

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0

    vmovsd  %xmm0, (%rax,%r9,8)

    incq    %r9
    jmp     .Lcol_loop

.Lcol_done:
    movq    (%rsp), %rax
    incq    %rax
    movq    %rax, (%rsp)
    jmp     .Lrow_loop

.Lrow_done:
    addq    $8, %rsp
    popq    %rdx
    popq    %rcx
    popq    %rax
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %rsi
    popq    %rdi
    ret

    .section .rodata
    .align 8
.Lconst_02:
    .double 0.2
