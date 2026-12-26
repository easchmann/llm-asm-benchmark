# =============================================================================
# jacobi2d.S -- 5-point Jacobi stencil with ping-pong buffers, AVX (no AVX-512)
#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI:
#     %rdi = tsteps    %rsi = n    %rdx = A    %rcx = B
#
# A and B are n x n double matrices, row-major (element (i,j) at i*n+j).
# One time step consists of two half steps:
#     B[i][j] = 0.2*(A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
#     A[i][j] = 0.2*(B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1])
# for interior elements only (1 <= i,j <= n-2); border rows/columns of both
# matrices are never written.
#
# The two half steps are the identical computation with the roles of A and B
# exchanged, so the function simply runs the same stencil pass 2*tsteps times,
# swapping source/destination base pointers after every pass.  Inside a pass,
# each row is processed with 4-wide (256-bit) AVX vectors: the horizontal
# left/right neighbours come from unaligned loads offset by one element, and
# the last (n-2)%4 columns of every row are handled by a small scalar loop.
#
# Assumes n >= 3 and tsteps >= 1 (still behaves sensibly otherwise).
# =============================================================================

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# Persistent registers:
#     %r8  source matrix base       %r9  destination matrix base
#     %r10 n                        %r11 row stride in bytes (8*n)
#     %rbp pass counter (2*tsteps)  %rbx (n-2) % 4  (scalar remainder)
# Per pass:  %r12 up row (i-1)  %r13 mid row (i)  %r14 down row (i+1)  %r15 out row
# Per row:   %rdi vector-loop count  %rsi scalar-loop count
#            %rcx byte offset of current column, %rdx row counter, %rax scratch
#            %ymm7 = broadcast of 0.2 (never modified)

jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                 # keep stack 16-byte aligned

    mov     %rsi, %r10               # %r10 = n
    mov     %rsi, %r11
    shl     $3, %r11                 # %r11 = 8*n = row stride in bytes
    lea     (%rdi,%rdi), %rbp        # %rbp = 2*tsteps half steps
    mov     %rdx, %r8                # %r8 = source matrix  = A
    mov     %rcx, %r9                # %r9 = destination    = B

    vbroadcastsd .Lcst(%rip), %ymm7  # %ymm7 = 0.2,0.2,0.2,0.2

    lea     -2(%r10), %rax           # interior elements per row: m = n-2
    mov     %rax, %rbx
    and     $3, %rbx                 # %rbx = m % 4 (scalar remainder)

.Lpass:
    # ---- (re)establish row pointers for one half step: dst = stencil(src) ----
    mov     %r8, %r12                # up row    = src            (row 0)
    lea     (%r8,%r11), %r13         # mid row   = src +   n      (row 1)
    lea     (%r8,%r11,2), %r14       # down row  = src + 2*n      (row 2)
    lea     (%r9,%r11), %r15         # out row   = dst +   n
    lea     -2(%r10), %rdx           # number of rows to update = n-2

    .p2align 4
.Lrow:
    mov     $8, %ecx                 # byte offset of first interior column (j=1)
    lea     -2(%r10), %rdi
    shr     $2, %rdi                 # full 4-element vectors per row = (n-2)/4
    test    %rdi, %rdi
    jz      2f

1:  vmovupd -8(%r13,%rcx,1), %ymm0   # src[i][j-1 .. j+2]   (left)
    vmovupd  (%r13,%rcx,1), %ymm1    # src[i][j   .. j+3]   (centre)
    vmovupd  8(%r13,%rcx,1), %ymm2   # src[i][j+1 .. j+4]   (right)
    vmovupd  (%r12,%rcx,1), %ymm3    # src[i-1][j .. j+3]   (up)
    vmovupd  (%r14,%rcx,1), %ymm4    # src[i+1][j .. j+3]   (down)
    vaddpd  %ymm0, %ymm2, %ymm0      # left + right          (independent tree)
    vaddpd  %ymm3, %ymm4, %ymm3      # up + down
    vaddpd  %ymm0, %ymm1, %ymm1      # centre + (left+right)
    vaddpd  %ymm3, %ymm1, %ymm1      # + (up+down)
    vmulpd  %ymm7, %ymm1, %ymm1      # * 0.2
    vmovupd %ymm1, (%r15,%rcx,1)     # dst[i][j .. j+3]
    add     $32, %rcx
    dec     %rdi
    jnz     1b

2:  test    %rbx, %rbx               # remaining (n-2)%4 interior columns
    jz      4f
    mov     %rbx, %rsi
    .p2align 4
3:  vmovsd  (%r13,%rcx,1), %xmm0     # src[i][j]     (centre)
    vmovsd   8(%r13,%rcx,1), %xmm1   # src[i][j+1]   (right)
    vaddsd  -8(%r13,%rcx,1), %xmm0, %xmm0   # + left
    vaddsd  %xmm1, %xmm0, %xmm0             # + right
    vmovsd  (%r12,%rcx,1), %xmm1     # src[i-1][j]   (up)
    vmovsd  (%r14,%rcx,1), %xmm2     # src[i+1][j]   (down)
    vaddsd  %xmm2, %xmm1, %xmm1             # up + down
    vaddsd  %xmm1, %xmm0, %xmm0             # + (up+down)
    vmulsd  %xmm7, %xmm0, %xmm0             # * 0.2
    vmovsd  %xmm0, (%r15,%rcx,1)            # dst[i][j]
    add     $8, %rcx
    dec     %rsi
    jnz     3b

4:  add     %r11, %r12               # advance all four row pointers
    add     %r11, %r13
    add     %r11, %r14
    add     %r11, %r15
    dec     %rdx
    jnz     .Lrow

    xchg    %r8, %r9                 # exchange source/destination: next half step
    dec     %rbp
    jnz     .Lpass

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .p2align 3
.Lcst:
    .double 0.2
