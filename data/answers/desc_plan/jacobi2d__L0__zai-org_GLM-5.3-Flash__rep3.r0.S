# jacobi2d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V.
#
# Performs tsteps Jacobi iterations; each iteration does
#   B = 0.2*stencil(A)   then   A = 0.2*stencil(B)
# over the interior 1 <= i,j <= n-2.  Borders are never written.
#
# Register usage:
#   rbx = tsteps counter      rbp = m = n-2
#   r12 = A                   r13 = B
#   r14 = row stride in bytes (8*n)
#   r15 = interior bytes per row (8*m)
#   ymm15 = broadcast 0.2
# Per phase row bases: rdx = row i-1, rcx = row i, r8 = row i+1, r9 = output row.
# Inner loop uses rax as a byte offset within the row; r10 = last full-block offset.
# Tail scalar counter: rsi; row counter: r11.

    .text
    .globl jacobi2d
    .type  jacobi2d, @function

# ---------------------------------------------------------------------------
# STENCIL macro: computes out-row (r9 base) from the three source rows
# (rdx = i-1, rcx = i, r8 = i+1) for all interior columns of one matrix pass.
# Row bases are advanced by the stride at the end of each row.
# ---------------------------------------------------------------------------
.macro STENCIL
.Lrow\@:
    mov   %rbp, %rsi
    and   $3, %esi                 # tail elements for this row = m & 3
    mov   $8, %rax                 # byte offset of first interior element (j=1)
.Lvec\@:
    cmp   %r10, %rax
    jg    .Ltail\@                 # no full 4-wide block left (signed test so m<4 exits)
    vmovupd -8(%rcx,%rax), %ymm1   # left  : cur[j0-1 .. j0+2]
    vaddpd  (%rcx,%rax), %ymm1, %ymm1   # center slots
    vaddpd  8(%rcx,%rax), %ymm1, %ymm1  # right slots
    vaddpd  (%rdx,%rax), %ymm1, %ymm1   # up row
    vaddpd  (%r8,%rax), %ymm1, %ymm1    # down row
    vmulpd  %ymm15, %ymm1, %ymm0
    vmovupd %ymm0, (%r9,%rax)
    add   $32, %rax
    jmp   .Lvec\@
.Ltail\@:
    test  %rsi, %rsi
    jz    .Lrowend\@
.Lsc\@:
    vmovsd -8(%rcx,%rax), %xmm1
    vaddsd (%rcx,%rax), %xmm1, %xmm1
    vaddsd 8(%rcx,%rax), %xmm1, %xmm1
    vaddsd (%rdx,%rax), %xmm1, %xmm1
    vaddsd (%r8,%rax), %xmm1, %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    vmovsd %xmm1, (%r9,%rax)
    add   $8, %rax
    dec   %rsi
    jnz   .Lsc\@
.Lrowend\@:
    add   %r14, %rdx               # advance to row i, i+1, i+2 and out-row
    add   %r14, %rcx
    add   %r14, %r8
    add   %r14, %r9
    dec   %r11
    jnz   .Lrow\@
.endm

jacobi2d:
    push  %rbx
    push  %rbp
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    sub   $8, %rsp                 # align stack (6 pushes + ret addr -> misaligned by 8)

    mov   %rdi, %rbx               # tsteps
    mov   %rsi, %rbp
    lea   -2(%rsi), %rbp           # m = n - 2 (interior rows / columns count)
    cmp   $1, %rbp
    jl    .Ldone                   # n <= 2: no interior, nothing to do
    mov   %rdx, %r12               # A
    mov   %rcx, %r13               # B
    lea   (,%rsi,8), %r14          # row stride in bytes = 8*n
    lea   (,%rbp,8), %r15          # interior bytes per row = 8*m
    lea   -24(%r15), %r10          # last full-block start offset = 8*m - 24
    vbroadcastsd .Lk02(%rip), %ymm15   # ymm15 = 0.2 in every lane

.Ltime:
    # ---- Phase 1: B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j]) ----
    mov   %r12, %rdx               # pUp  = A row 0   (up neighbor of interior row 1)
    lea   (%r12,%r14), %rcx        # pMid = A row 1
    lea   (%r12,%r14,2), %r8       # pDn  = A row 2
    lea   (%r13,%r14), %r9         # pOut = B row 1
    mov   %rbp, %r11               # m interior rows
    STENCIL

    # ---- Phase 2: A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j]) ----
    mov   %r13, %rdx
    lea   (%r13,%r14), %rcx
    lea   (%r13,%r14,2), %r8
    lea   (%r12,%r14), %r9         # pOut = A row 1
    mov   %rbp, %r11
    STENCIL

    dec   %rbx
    jnz   .Ltime

.Ldone:
    vzeroupper
    add   $8, %rsp
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbp
    pop   %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lk02:
    .long  0x9999999A              # bits of double 0.2 (little-endian)
    .long  0x3FC99999
