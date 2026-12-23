/*
 * x86-64 AT&T-syntax implementation of:
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * repeat tsteps times:
 *     for interior (i,j): B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
 *     for interior (i,j): A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
 *
 * System V AMD64 calling convention:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

.section .rodata
.align 8
.Lconst_pt2:
    .double 0.2

.text
.globl jacobi2d
.type jacobi2d, @function

/*
 * STENCIL_PASS srcreg, dstreg
 *
 * Preconditions (persistent registers set up by caller code):
 *   %rbx = n
 *   %r14 = n-2  (inclusive upper bound for both i and j, lower bound is 1)
 *   %r15 = n*8  (row stride in bytes)
 *   %ymm0       = four copies of the double constant 0.2
 *
 * srcreg/dstreg must be one of %r12/%r13 (read-only base pointers, not
 * clobbered by this macro).
 *
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, ymm1-ymm5/xmm1-xmm2
 */
.macro STENCIL_PASS srcreg, dstreg
    mov $1, %r10                       # r10 = i, starts at 1
.LrowLoop\@:
    cmp %r14, %r10
    jg  .LrowDone\@

    mov  %r10, %rax
    imul %r15, %rax                    # rax = i * rowStrideBytes
    lea  (\srcreg, %rax), %r8          # r8  = &src[i][0]
    mov  %r8, %r9
    sub  %r15, %r9                     # r9  = &src[i-1][0]
    lea  (%r8, %r15), %r11             # r11 = &src[i+1][0]
    lea  (\dstreg, %rax), %rdi         # rdi = &dst[i][0]

    mov $1, %rsi                       # rsi = j, starts at 1
.LcolVec\@:
    mov  %r14, %rcx
    sub  %rsi, %rcx
    inc  %rcx                          # rcx = remaining count from j..n-2
    cmp  $4, %rcx
    jl   .LcolScalar\@

    lea  (,%rsi,8), %rdx                # rdx = j*8 (byte offset)
    vmovupd   (%r8,%rdx), %ymm1         # center  src[i][j..j+3]
    vmovupd -8(%r8,%rdx), %ymm2         # left    src[i][j-1..j+2]
    vmovupd  8(%r8,%rdx), %ymm3         # right   src[i][j+1..j+4]
    vmovupd   (%r9,%rdx), %ymm4         # up      src[i-1][j..j+3]
    vmovupd   (%r11,%rdx), %ymm5        # down    src[i+1][j..j+3]
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rdx)

    add $4, %rsi
    jmp .LcolVec\@

.LcolScalar\@:
    cmp %r14, %rsi
    jg  .LrowNext\@

    lea  (,%rsi,8), %rdx
    movsd   (%r8,%rdx), %xmm1
    movsd -8(%r8,%rdx), %xmm2
    addsd %xmm2, %xmm1
    movsd  8(%r8,%rdx), %xmm2
    addsd %xmm2, %xmm1
    movsd  (%r9,%rdx), %xmm2
    addsd %xmm2, %xmm1
    movsd  (%r11,%rdx), %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdi,%rdx)

    inc %rsi
    jmp .LcolScalar\@

.LrowNext\@:
    inc %r10
    jmp .LrowLoop\@

.LrowDone\@:
.endm

jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    mov %rdi, %rbp        # rbp = tsteps counter
    mov %rsi, %rbx        # rbx = n
    mov %rdx, %r12        # r12 = A
    mov %rcx, %r13        # r13 = B

    test %rbp, %rbp
    jle  .Ldone

    lea -2(%rbx), %r14    # r14 = n-2
    test %r14, %r14
    jle  .Ldone

    mov %rbx, %r15
    shl $3, %r15          # r15 = n*8 (row stride in bytes)

    vbroadcastsd .Lconst_pt2(%rip), %ymm0   # ymm0 = {0.2,0.2,0.2,0.2}

.Lts_loop:
    STENCIL_PASS %r12, %r13      # B = stencil(A)
    STENCIL_PASS %r13, %r12      # A = stencil(B)
    dec %rbp
    jnz .Lts_loop

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size jacobi2d, .-jacobi2d
