    .text
    .globl jacobi2d
    .type  jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Register plan (outer function, callee-saved used as state):
#   rbx = tsteps counter
#   rbp = n
#   r12 = pointer to A
#   r13 = pointer to B
#   r14 = rowbytes = n * 8
#   ymm15 = broadcast 0.2 (constant; kernel only reads it)
#
# Kernel .Lkern: computes dst = 0.2 * 5-point stencil of src on all
# interior points 1 <= i,j <= n-2.
#   r8 = src pointer, r9 = dst pointer (set by caller).
# Kernel scratch: rax, rcx, rdx, rsi, rdi, r8-r11, ymm0-ymm2.

jacobi2d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14

    mov  %rdi, %rbx              # tsteps
    mov  %rsi, %rbp              # n
    mov  %rdx, %r12              # A
    mov  %rcx, %r13              # B
    mov  %rbp, %r14
    shl  $3, %r14                # rowbytes = n * 8

    vbroadcastsd .Lc02(%rip), %ymm15   # ymm15 = 0.2

.Lstep:
    # Pass 1: B = 0.2 * stencil(A)
    mov  %r12, %r8
    mov  %r13, %r9
    call .Lkern
    # Pass 2: A = 0.2 * stencil(B)
    mov  %r13, %r8
    mov  %r12, %r9
    call .Lkern
    dec  %rbx
    jnz  .Lstep

    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

# ---------------------------------------------------------------------------
# .Lkern: dst(i,j) = 0.2*( src(i,j) + src(i,j-1) + src(i,j+1)
#                        + src(i-1,j) + src(i+1,j) ), 1 <= i,j <= n-2
# in: r8 = src, r9 = dst; uses rbp = n, r14 = rowbytes, ymm15 = 0.2
# ---------------------------------------------------------------------------
.Lkern:
    lea  (%r8,%r14), %r10        # r10 = src row 1 (first interior row)
    lea  (%r9,%r14), %r9         # r9  = dst row 1
    lea  (%r8,%r14,2), %rsi      # rsi = src row 2
    mov  %rbp, %rdi
    sub  $2, %rdi                # number of interior rows = n - 2

.Li_loop:
    # m = number of interior columns = n - 2
    mov  %rbp, %rax
    sub  $2, %rax
    mov  %rax, %rcx
    shr  $2, %rcx                # chunks of 4 doubles
    mov  $8, %rax                # byte offset of j = 1 within the row
    test %rcx, %rcx
    jz   .Lvec_done

.Lv_loop:
    vmovupd (%r10,%rax), %ymm0   # src(i,   j .. j+3)   center
    vmovupd (%r8, %rax), %ymm1   # src(i-1, j .. j+3)   up
    vmovupd (%rsi,%rax), %ymm2   # src(i+1, j .. j+3)   down
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd -8(%r10,%rax), %ymm1 # src(i, j-1 .. j+2)   left
    vmovupd  8(%r10,%rax), %ymm2 # src(i, j+1 .. j+4)   right
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax)
    add  $32, %rax
    dec  %rcx
    jnz  .Lv_loop

.Lvec_done:
    # scalar tail: remaining interior columns (offset < rowbytes - 8,
    # i.e. j <= n - 2)
    mov  %r14, %rcx
    sub  $8, %rcx                # end offset = (n-1)*8
.Lt_loop:
    vmovsd (%r10,%rax), %xmm0    # center
    vmovsd (%r8, %rax), %xmm1    # up
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%rsi,%rax), %xmm1    # down
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd -8(%r10,%rax), %xmm2  # left
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd  8(%r10,%rax), %xmm2  # right
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%rax)
    add  $8, %rax
    cmp  %rcx, %rax
    jb   .Lt_loop

    # advance all row pointers by one row
    add  %r14, %r8
    add  %r14, %r9
    add  %r14, %r10
    add  %r14, %rsi
    dec  %rdi
    jg   .Li_loop
    ret

    .section .rodata
    .align 8
.Lc02:
    .quad 0x3FC999999999999A     # 0.2 as IEEE-754 double
