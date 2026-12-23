# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
#   x1 := x1 + A  * y_1     (per row i: x1[i] += dot(A[i,:], y_1))
#   x2 := x2 + A^T * y_2    (per row i: x2[j] += y_2[i] * A[i,j]  -> axpy)
#
# A is n x n row-major: A[i,j] = A[i*n + j].  n >= 1, arrays do not overlap.
#
# Register map:
#   r9  : row counter (n .. 1)
#   r10 : n * 8                (byte length of one row / end of row)
#   r11 : (n & ~15) * 8        (limit for the 16-double unrolled loops)
#   rbp : pointer to current row of A (walks forward by n*8)
#   r12 : y_1 (base pointer)
#   r13 : pointer to current element of y_2 (walks by 8)
#   r14 : x2 (base pointer)
#   r15 : pointer to current element of x1 (walks by 8)
#   rax : byte offset j within current row
#   rdx : scratch (upper bound computation in the 4-element tail loops)
#
# Only SSE2/AVX instructions are used (no FMA, no AVX-512).

    .text
    .p2align 4
    .globl mvt
    .type  mvt, @function
mvt:
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %r9,  %rbp                 # rbp = A
    mov  %rcx, %r12                 # r12 = y_1
    mov  %r8,  %r13                 # r13 = y_2 (walks)
    mov  %rdx, %r14                 # r14 = x2
    mov  %rsi, %r15                 # r15 = x1 (walks)

    mov  %rdi, %r9                  # r9  = n (row counter)
    mov  %rdi, %r10
    shl  $3,   %r10                 # r10 = n * 8
    mov  %rdi, %r11
    and  $-16, %r11
    shl  $3,   %r11                 # r11 = (n & ~15) * 8

.Lrow_loop:
    vbroadcastsd (%r13), %ymm4      # ymm4 = y_2[i] broadcast to all lanes

    # ------------------------------------------------------------------
    # x1[i] += dot( A[i,:], y_1 )
    # ------------------------------------------------------------------
    vxorps %ymm0, %ymm0, %ymm0
    vxorps %ymm1, %ymm1, %ymm1
    vxorps %ymm2, %ymm2, %ymm2
    vxorps %ymm3, %ymm3, %ymm3
    xor    %eax, %eax
.Ldot16:
    cmp    %r11, %rax
    jae    .Ldot4
    vmovupd    (%rbp,%rax),  %ymm5
    vmulpd     (%r12,%rax),  %ymm5, %ymm5
    vaddpd     %ymm5, %ymm0, %ymm0
    vmovupd  32(%rbp,%rax),  %ymm5
    vmulpd   32(%r12,%rax),  %ymm5, %ymm5
    vaddpd     %ymm5, %ymm1, %ymm1
    vmovupd  64(%rbp,%rax),  %ymm5
    vmulpd   64(%r12,%rax),  %ymm5, %ymm5
    vaddpd     %ymm5, %ymm2, %ymm2
    vmovupd  96(%rbp,%rax),  %ymm5
    vmulpd   96(%r12,%rax),  %ymm5, %ymm5
    vaddpd     %ymm5, %ymm3, %ymm3
    add    $128, %rax
    jmp    .Ldot16

.Ldot4:                             # remaining multiples of 4 elements
    lea    32(%rax), %rdx
    cmp    %r10, %rdx
    ja     .Ldot_red
    vmovupd (%rbp,%rax),  %ymm5
    vmulpd  (%r12,%rax),  %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    add    $32, %rax
    jmp    .Ldot4

.Ldot_red:                          # horizontal reduction of ymm0..3
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0      # xmm0 lane 0 = dot product (vector part)

.Ldot_s:                            # scalar tail: leftover 0..3 elements
    cmp    %r10, %rax
    jae    .Lx1_store
.Ldot_tail:
    vmovsd (%rbp,%rax), %xmm5
    vmulsd (%r12,%rax), %xmm5, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    add    $8, %rax
    cmp    %r10, %rax
    jb     .Ldot_tail

.Lx1_store:                         # x1[i] += dot product
    vmovsd (%r15), %xmm5
    vaddsd %xmm0, %xmm5, %xmm5
    vmovsd %xmm5, (%r15)
    add    $8, %r15

    # ------------------------------------------------------------------
    # x2[:] += y_2[i] * A[i,:]   (axpy row; accumulates A^T * y_2)
    # ------------------------------------------------------------------
    xor    %eax, %eax
.Lax16:
    cmp    %r11, %rax
    jae    .Lax4
    vmulpd     (%rbp,%rax),  %ymm4, %ymm5
    vaddpd     (%r14,%rax),  %ymm5, %ymm5
    vmovupd    %ymm5, (%r14,%rax)
    vmulpd   32(%rbp,%rax),  %ymm4, %ymm6
    vaddpd   32(%r14,%rax),  %ymm6, %ymm6
    vmovupd    %ymm6, 32(%r14,%rax)
    vmulpd   64(%rbp,%rax),  %ymm4, %ymm5
    vaddpd   64(%r14,%rax),  %ymm5, %ymm5
    vmovupd    %ymm5, 64(%r14,%rax)
    vmulpd   96(%rbp,%rax),  %ymm4, %ymm6
    vaddpd   96(%r14,%rax),  %ymm6, %ymm6
    vmovupd    %ymm6, 96(%r14,%rax)
    add    $128, %rax
    jmp    .Lax16

.Lax4:                              # remaining multiples of 4 elements
    lea    32(%rax), %rdx
    cmp    %r10, %rdx
    ja     .Lax_s
    vmulpd  (%rbp,%rax),  %ymm4, %ymm5
    vaddpd  (%r14,%rax),  %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax)
    add    $32, %rax
    jmp    .Lax4

.Lax_s:                             # scalar tail: leftover 0..3 elements
    cmp    %r10, %rax
    jae    .Lrow_next
.Lax_tail:
    vmulsd (%rbp,%rax), %xmm4, %xmm5
    vaddsd (%r14,%rax), %xmm5, %xmm5
    vmovsd %xmm5, (%r14,%rax)
    add    $8, %rax
    cmp    %r10, %rax
    jb     .Lax_tail

.Lrow_next:
    add    %r10, %rbp               # advance to next row of A
    add    $8,   %r13               # next y_2 element
    add    $8,   %r15               # next x_1 element
    dec    %r9
    jnz    .Lrow_loop

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
