# ---------------------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)
#
#   System V AMD64, GNU as (AT&T syntax).
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
#   Performs tsteps time steps; each step is
#       B = A + 0.125*(Di A + Dj A + Dk A)   (A -> B)
#       A = B + 0.125*(Di B + Dj B + Dk B)   (B -> A)
#   Interior points 1..n-2 in each dimension are updated, boundaries of both
#   arrays are never written.
#
#   The whole operation is expressed as 2*tsteps identical "passes"
#   (src -> dst), swapping src/dst between passes.  Arithmetic follows the
#   naive scalar evaluation order exactly (also bitwise, per lane):
#       t1 = A[i+1] - 2c + A[i-1]
#       t2 = A[j+1] - 2c + A[j-1]
#       t3 = A[k+1] - 2c + A[k-1]
#       dst = c + 0.125*(((t1 + t2) + t3))
#
#   The inner k loop is vectorized 4 lanes at a time with AVX over the
#   interior range; the remaining interior points are done with scalar SSE.
#   Vector coverage: k = 1 .. 4*((n-2)/4), scalar tail covers the rest, so
#   every load and store stays inside the row.
# ---------------------------------------------------------------------------

    .text
    .globl heat3d
    .type   heat3d, @function

# register map (callee-saved kept across everything):
#   r12 = src array base      r13 = dst array base
#   r14 = n                   r15 = remaining pass count
#   rbx = 8*n (row bytes)     rbp = loop temp (vector count / scalar limit)
#   r9  = i-loop counter      r11 = j-loop counter
# per (i,j): rdi = center row (src), rsi = center row (dst),
#            rcx = A[i+1] row, rdx = A[i-1] row, r8 = A[j+1] row, rax = A[j-1] row,
#            r10 = byte offset of k within the row

heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vmovapd .LC0(%rip), %ymm15        # ymm15/xmm15 = 0.125 broadcast
    mov     %rsi, %r14                # n
    lea     (%rdi,%rdi), %r15         # 2*tsteps passes
    mov     %rdx, %r12                # src = A
    mov     %rcx, %r13                # dst = B

.Lpass_loop:
    mov     %r14, %rbx
    shl     $3, %rbx                  # rbx = 8n  (bytes per row)
    mov     %r14, %r9
    sub     $2, %r9                   # i iterations = n-2

.Li_loop:
    # ---- row pointers for plane i, row j = 1 ----
    mov     %r14, %rax
    dec     %rax
    sub     %r9, %rax                 # rax = i
    imul    %rbx, %rax                # i * 8n
    imul    %r14, %rax                # i * 8n^2 bytes
    lea     (%r12,%rax), %rdi         # src plane i
    add     %rbx, %rdi                # + row j = 1
    lea     (%r13,%rax), %rsi         # dst plane i
    add     %rbx, %rsi                # + row j = 1
    mov     %r14, %r11
    sub     $2, %r11                  # j iterations = n-2

.Lj_loop:
    # ---- neighbor row pointers ----
    mov     %rbx, %rax
    imul    %r14, %rax                # rax = 8n^2 (plane bytes)
    lea     (%rdi,%rax), %rcx         # A[i+1][j][*]
    mov     %rdi, %rdx
    sub     %rax, %rdx                # A[i-1][j][*]
    lea     (%rdi,%rbx), %r8          # A[i][j+1][*]
    mov     %rdi, %rax
    sub     %rbx, %rax                # A[i][j-1][*]

    mov     %r14, %rbp
    sub     $2, %rbp
    shr     $2, %rbp                  # number of full interior vectors = (n-2)/4
    mov     $8, %r10                  # r10 = byte offset of k = 1
    test    %rbp, %rbp
    je      .Lscalar

.Lvec_loop:
    vmovupd (%rdi,%r10), %ymm0        # c
    vaddpd  %ymm0, %ymm0, %ymm2       # 2c
    vmovupd (%rcx,%r10), %ymm1        # A[i+1]
    vsubpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%rdx,%r10), %ymm1, %ymm1 # + A[i-1]     -> t1
    vmovupd (%r8,%r10), %ymm3         # A[j+1]
    vsubpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rax,%r10), %ymm3, %ymm3 # + A[j-1]     -> t2
    vaddpd  %ymm3, %ymm1, %ymm1       # t1 + t2
    vmovupd 8(%rdi,%r10), %ymm3       # A[k+1]
    vsubpd  %ymm2, %ymm3, %ymm3
    vaddpd  -8(%rdi,%r10), %ymm3, %ymm3   # + A[k-1] -> t3
    vaddpd  %ymm3, %ymm1, %ymm1       # t1 + t2 + t3
    vmulpd  %ymm15, %ymm1, %ymm1      # * 0.125
    vaddpd  %ymm1, %ymm0, %ymm0       # c + 0.125*D
    vmovupd %ymm0, (%rsi,%r10)        # store dst row (all lanes interior)
    add     $32, %r10
    dec     %rbp
    jnz     .Lvec_loop

.Lscalar:
    lea     -16(%rbx), %rbp           # byte offset of last interior k: (n-2)*8
.Lsc_loop:
    vmovsd  (%rdi,%r10), %xmm0        # c
    vaddsd  %xmm0, %xmm0, %xmm2       # 2c
    vmovsd  (%rcx,%r10), %xmm1        # A[i+1]
    vsubsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rdx,%r10), %xmm1, %xmm1 # + A[i-1]     -> t1
    vmovsd  (%r8,%r10), %xmm3         # A[j+1]
    vsubsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rax,%r10), %xmm3, %xmm3 # + A[j-1]     -> t2
    vaddsd  %xmm3, %xmm1, %xmm1       # t1 + t2
    vmovsd  8(%rdi,%r10), %xmm3       # A[k+1]
    vsubsd  %xmm2, %xmm3, %xmm3
    vaddsd  -8(%rdi,%r10), %xmm3, %xmm3   # + A[k-1] -> t3
    vaddsd  %xmm3, %xmm1, %xmm1       # t1 + t2 + t3
    vmulsd  %xmm15, %xmm1, %xmm1      # * 0.125
    vaddsd  %xmm1, %xmm0, %xmm0       # c + 0.125*D
    vmovsd  %xmm0, (%rsi,%r10)
    add     $8, %r10
    cmp     %rbp, %r10
    jbe     .Lsc_loop

    add     %rbx, %rdi                # next row (j+1)
    add     %rbx, %rsi
    dec     %r11
    jnz     .Lj_loop

    dec     %r9
    jnz     .Li_loop

    xchg    %r12, %r13                # swap src/dst for the second half-step
    dec     %r15
    jnz     .Lpass_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .balign 32
.LC0:
    .double 0.125, 0.125, 0.125, 0.125
