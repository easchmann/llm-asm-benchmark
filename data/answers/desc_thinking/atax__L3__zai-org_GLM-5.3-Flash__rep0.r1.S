# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# tmp[i] = sum_j A[i*n+j] * x[j]      (A * x)
# y[j]   = sum_i A[i*n+j] * tmp[i]    (A^T * tmp)
#
# GNU assembler, AT&T syntax, System V AMD64, Linux.
# AVX (256-bit) vector loops, scalar double math for tails.
#
# Register map:
#   r14 = m   (kept pristine for phase 2)
#   r12 = n
#   r13 = x
#   r15 = tmp cursor
#   rbx = A row cursor
#   r10/r11 = inner-loop pointers
#   rdi (phase 1) / rax (phase 2) = throwaway loop counters
#   y = %r8 (never clobbered)

    .text
    .p2align 4
    .globl atax
    .type atax, @function
atax:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rsi, %r12               # r12 = n (persists through everything)
    movq  %rdi, %r14               # r14 = m (kept pristine: phase 1 does NOT consume it)
    movq  %rcx, %r13               # r13 = x
    movq  %r9,  %r15               # r15 = tmp
    movq  %rdx, %rbx               # rbx = A row cursor

    # ------------------------------------------------------------
    # Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]
    # Loop counter: %rdi (caller-saved copy of m, consumed here)
    # ------------------------------------------------------------
.row_loop1:
    vxorpd %ymm0, %ymm0, %ymm0     # vector accumulator
    vxorpd %xmm1, %xmm1, %xmm1     # scalar tail accumulator

    movq  %r12, %rcx
    shrq  $2, %rcx                 # floor(n/4) 4-wide chunks
    movq  %rbx, %r10               # walk A row
    movq  %r13, %r11               # walk x
    testq %rcx, %rcx
    jz    .tail1
.veclp1:
    vmovupd (%r10), %ymm2
    vmovupd (%r11), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq  $32, %r10
    addq  $32, %r11
    decq  %rcx
    jnz   .veclp1
.tail1:
    movq  %r12, %rsi
    andq  $-4, %rsi                # elements already processed by vector loop
    movq  %r12, %rcx
    andq  $3, %rcx                 # remainder count
    leaq  (%rbx,%rsi,8), %r10
    leaq  (%r13,%rsi,8), %r11
    testq %rcx, %rcx
    jz    .row_done1
.sclp1:
    vmovsd (%r10), %xmm2
    vmulsd (%r11), %xmm2, %xmm2
    addsd %xmm2, %xmm1
    addq  $8, %r10
    addq  $8, %r11
    decq  %rcx
    jnz   .sclp1
.row_done1:
    vextractf128 $1, %ymm0, %xmm2  # horizontal sum of the 4 lanes
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0    # both lanes = total
    addsd  %xmm1, %xmm0            # add scalar tail
    vmovsd %xmm0, (%r15)
    addq  $8, %r15
    leaq  (%rbx,%r12,8), %rbx      # advance to next A row
    decq  %rdi                     # consume the throwaway m copy only
    jnz   .row_loop1

    # ------------------------------------------------------------
    # Phase 2: zero y; y[j] += A[i*n+j] * tmp[i] over all rows i
    # ------------------------------------------------------------
    vxorpd %ymm1, %ymm1, %ymm1
    movq  %r8, %r11
    movq  %r12, %rcx
    shrq  $2, %rcx
    testq %rcx, %rcx
    jz    .ztail
.zlp:
    vmovupd %ymm1, (%r11)
    addq  $32, %r11
    decq  %rcx
    jnz   .zlp
.ztail:
    movq  %r12, %rcx
    andq  $3, %rcx
    testq %rcx, %rcx
    jz    .zdone
.zslp:
    vmovsd %xmm1, (%r11)
    addq  $8, %r11
    decq  %rcx
    jnz   .zslp
.zdone:

    movq  %r9,  %r15               # restart tmp cursor
    movq  %rdx, %rbx               # restart A row cursor
    movq  %r14, %rax               # row counter = m, from the PRISTINE copy

.row_loop2:
    vbroadcastsd (%r15), %ymm0     # all lanes = tmp[i]
    movq  %r8,  %r11               # walk y
    movq  %rbx, %r10               # walk A row
    movq  %r12, %rcx
    shrq  $2, %rcx
    testq %rcx, %rcx
    jz    .tail2
.veclp2:
    vmovupd (%r11), %ymm1
    vmovupd (%r10), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r11)
    addq  $32, %r10
    addq  $32, %r11
    decq  %rcx
    jnz   .veclp2
.tail2:
    movq  %r12, %rsi
    andq  $-4, %rsi
    movq  %r12, %rcx
    andq  $3, %rcx
    leaq  (%r8,%rsi,8), %r11
    leaq  (%rbx,%rsi,8), %r10
    testq %rcx, %rcx
    jz    .row_done2
.sclp2:
    vmovsd (%r11), %xmm1
    vmovsd (%r10), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r11)
    addq  $8, %r10
    addq  $8, %r11
    decq  %rcx
    jnz   .sclp2
.row_done2:
    addq  $8, %r15
    leaq  (%rbx,%r12,8), %rbx
    decq  %rax
    jnz   .row_loop2

    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
