# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 calling convention:
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Strategy: one helper routine performs a single sweep (src -> dst),
# vectorized with AVX (4 doubles per iteration), with a scalar tail
# for the remaining columns. Called twice per timestep (A->B, then B->A).

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r15        # r15 = tsteps
    movq    %rsi, %r14        # r14 = n
    movq    %rdx, %r12        # r12 = A
    movq    %rcx, %r13        # r13 = B

    leaq    -1(%r14), %rbx    # rbx = n-1 (exclusive bound for i and j, start=1)

    cmpq    $1, %rbx
    jle     .Ldone            # n < 3: no interior -> nothing to do
    testq   %r15, %r15
    jle     .Ldone

.Ltstep_loop:
    movq    %r12, %rdi
    movq    %r13, %rsi
    movq    %r14, %rdx
    movq    %rbx, %rcx
    call    jacobi2d_sweep

    movq    %r13, %rdi
    movq    %r12, %rsi
    movq    %r14, %rdx
    movq    %rbx, %rcx
    call    jacobi2d_sweep

    decq    %r15
    jnz     .Ltstep_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size jacobi2d, .-jacobi2d

# ---------------------------------------------------------------
# jacobi2d_sweep(src=rdi, dst=rsi, n=rdx, limit=rcx)
#   limit = n-1 ; loops: i,j from 1 to limit-1 inclusive (i.e. while < limit)
# Fully self-contained; saves/restores all registers it uses except
# return value (none) and rsp-based stack discipline.
# ---------------------------------------------------------------
    .type jacobi2d_sweep, @function
jacobi2d_sweep:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r12        # r12 = src
    movq    %rsi, %r13        # r13 = dst
    movq    %rdx, %r14        # r14 = n
    movq    %rcx, %r15        # r15 = limit (n-1)

    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %rbp        # rbp = row stride in bytes (n*8)

    vbroadcastsd .Lc02(%rip), %ymm15   # ymm15 = {0.2,0.2,0.2,0.2}

    movq    $1, %rbx          # rbx = i, starts at 1

.Li_loop:
    cmpq    %r15, %rbx
    jge     .Li_done

    # Compute row pointers for this i
    movq    %rbx, %rax
    imulq   %r14, %rax             # rax = i*n
    leaq    (%r12,%rax,8), %r8     # r8  = src row i      pointer
    leaq    (%r8,%rbp), %r9        # r9  = src row i+1    pointer
    subq    %rbp, %r8              # temporarily r8 = src row i-1 ??? NO - need row i too.

    # Redo cleanly without destructive overwrite:
    movq    %rbx, %rax
    imulq   %r14, %rax             # rax = i*n
    leaq    (%r12,%rax,8), %r8     # r8  = src row i      pointer  (src + i*n*8)
    leaq    (%r8,%rbp), %r9        # r9  = src row i+1 pointer
    leaq    (%r8), %r10
    subq    %rbp, %r10             # r10 = src row i-1 pointer
    leaq    (%r13,%rax,8), %r11    # r11 = dst row i pointer

    # j loop, vectorized 4 at a time, j from 1 to limit-1 inclusive
    movq    $1, %rcx               # rcx = j

.Lj_vec_loop:
    # need j+3 <= limit-1  =>  j <= limit-4  => j+4 <= limit
    leaq    4(%rcx), %rdx
    cmpq    %r15, %rdx
    jg      .Lj_scalar

    # load A[i][j..j+3] center
    vmovupd (%r8,%rcx,8), %ymm0        # center: row i, cols j..j+3
    vmovupd -8(%r8,%rcx,8), %ymm1      # left:   row i, cols j-1..j+2
    vmovupd 8(%r8,%rcx,8), %ymm2       # right:  row i, cols j+1..j+4
    vmovupd (%r9,%rcx,8), %ymm3        # down:   row i+1, cols j..j+3
    vmovupd (%r10,%rcx,8), %ymm4       # up:     row i-1, cols j..j+3

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%r11,%rcx,8)

    addq    $4, %rcx
    jmp     .Lj_vec_loop

.Lj_scalar:
    cmpq    %r15, %rcx
    jge     .Lj_done

    vmovsd  (%r8,%rcx,8), %xmm0        # center
    vmovsd  -8(%r8,%rcx,8), %xmm1      # left
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%r8,%rcx,8), %xmm1       # right
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r9,%rcx,8), %xmm1        # down
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r10,%rcx,8), %xmm1       # up
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0

    vmovsd  %xmm0, (%r11,%rcx,8)

    incq    %rcx
    jmp     .Lj_scalar

.Lj_done:
    incq    %rbx
    jmp     .Li_loop

.Li_done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size jacobi2d_sweep, .-jacobi2d_sweep

    .section .rodata
    .align 32
.Lc02:
    .double 0.2
