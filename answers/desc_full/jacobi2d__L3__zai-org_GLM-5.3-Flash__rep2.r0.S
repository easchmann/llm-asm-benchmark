# jacobi2d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, System V AMD64.
# Uses AVX2 (vbroadcastsd) plus SSE2-scalar-tail via VEX encodings.
#
# A and B are n x n row-major double matrices. Interior elements
# (1 <= i,j <= n-2) of the destination get 0.2 * (center + up + down + left + right)
# computed from the source matrix. Borders are left untouched.
# Each timestep: A -> B, then B -> A.

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# Register map (callee-saved used):
#   rbx : tsteps remaining
#   rbp : B base pointer
#   r12 : row stride in bytes (n * 8)
#   r13 : A base pointer
#   r14 : current row offset in bytes (i * rowstride)
#   r15 : current column offset in bytes (j * 8)
#   rdi : column limit, last interior column offset = (n-2)*8
#   rcx : vector limit, last 4-lane block start offset = (n-2)*8 - 24
#   rsi : row limit = (n-1) * rowstride
#   scratch: rax, rdx, r8-r11, xmm/ymm0-4
#   ymm5 : broadcast 0.2 (kept live across the whole computation)

jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %rbx              # tsteps
    movq    %rdx, %r13              # A
    movq    %rcx, %rbp              # B

    movq    %rsi, %r12
    shlq    $3, %r12                # rowstride = n*8

    movq    %rsi, %rdi
    shlq    $3, %rdi
    subq    $16, %rdi               # col limit = (n-2)*8  (offset of column n-2)
    leaq    -24(%rdi), %rcx         # vector limit = (n-2)*8 - 24
                                    # (signed; negative for narrow n -> vec loop skipped)

    decq    %rsi
    imulq   %r12, %rsi              # row limit = (n-1)*rowstride

    vbroadcastsd CONST5(%rip), %ymm5   # constant 0.2 in every lane

.Ltimestep:
    # ================= half 1: A -> B =================
    movq    %r12, %r14              # first interior row offset (i = 1)
.LrowA:
    leaq    (%r13,%r14), %r10       # up row   (i-1)
    subq    %r12, %r10
    leaq    (%r10,%r12), %r8        # center row (i)
    leaq    (%r8,%r12), %r9         # down row (i+1)
    leaq    (%rbp,%r14), %r11       # destination row in B

    movq    $8, %r15                # column offset of j = 1
.LvecA:
    cmpq    %rcx, %r15
    jg      .LtailA                 # 4-column block would overrun interior
    vmovupd (%r10,%r15), %ymm0      # up    (i-1, j..j+3)
    vmovupd (%r9,%r15),  %ymm1      # down  (i+1, j..j+3)
    vaddpd  %ymm1, %ymm0, %ymm0     # center+up+down (per lane, IEEE order)
    vmovupd (%r8,%r15),  %ymm1      # center
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd -8(%r8,%r15), %ymm1     # left  (i, j-1..j+2)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r8,%r15),  %ymm1     # right (i, j+1..j+4)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r15)      # store B(i, j..j+3)
    addq    $32, %r15
    jmp     .LvecA

.LtailA:
    cmpq    %rdi, %r15
    jg      .LnextrowA
    vmovsd  (%r8,%r15),  %xmm0      # center
    vmovsd  (%r10,%r15), %xmm1      # up
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r9,%r15),  %xmm1      # down
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  -8(%r8,%r15), %xmm1     # left
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%r8,%r15),  %xmm1     # right
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r15)      # store B(i, j)
    addq    $8, %r15
    jmp     .LtailA

.LnextrowA:
    addq    %r12, %r14
    cmpq    %rsi, %r14
    jb      .LrowA

    # ================= half 2: B -> A =================
    movq    %r12, %r14
.LrowB:
    leaq    (%rbp,%r14), %r10       # up row   (i-1)
    subq    %r12, %r10
    leaq    (%r10,%r12), %r8        # center row (i)
    leaq    (%r8,%r12), %r9         # down row (i+1)
    leaq    (%r13,%r14), %r11       # destination row in A

    movq    $8, %r15
.LvecB:
    cmpq    %rcx, %r15
    jg      .LtailB
    vmovupd (%r10,%r15), %ymm0
    vmovupd (%r9,%r15),  %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r8,%r15),  %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd -8(%r8,%r15), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r8,%r15),  %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r15)      # store A(i, j..j+3)
    addq    $32, %r15
    jmp     .LvecB

.LtailB:
    cmpq    %rdi, %r15
    jg      .LnextrowB
    vmovsd  (%r8,%r15),  %xmm0
    vmovsd  (%r10,%r15), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r9,%r15),  %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  -8(%r8,%r15), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%r8,%r15),  %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r15)      # store A(i, j)
    addq    $8, %r15
    jmp     .LtailB

.LnextrowB:
    addq    %r12, %r14
    cmpq    %rsi, %r14
    jb      .LrowB

    # ---------- end of timestep ----------
    decq    %rbx
    jnz     .Ltimestep

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
    .align  32
CONST5:
    .double 0.2
