# ---------------------------------------------------------------------------
# mvt.S
#
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
#   x1[i] += sum_j A[i*n+j] * y_1[j]      (A * y_1 added to x1)
#   x2[i] += sum_j A[j*n+i] * y_2[j]      (A^T * y_2 added to x2)
#
# GNU assembler, AT&T syntax, x86-64 System V ABI (Linux).
# Uses AVX 256-bit floating point only (no FMA3/AVX-512): every
# multiply is vmulpd and every accumulate is vaddpd/vaddsd.
# No function calls. n >= 1, runtime value; nothing is overwritten,
# the input values of x1/x2 are added to.
# ---------------------------------------------------------------------------
    .text
    .globl  mvt
    .type   mvt, @function
    .p2align 4
mvt:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12
    shl     $3, %r12            # r12 = 8*n : byte stride between rows of A
    mov     %rcx, %r15          # r15 = y_1 base (rcx is clobbered in part 1)
    mov     %r8,  %r13          # r13 = y_2 base (r8 reused as counter)
    mov     %rdx, %r14          # r14 = x2 base  (rdx clobbered later)

# ===========================================================================
# Part 1: x1[i] += sum_j A[i*n+j] * y_1[j]
# One dot product per row of A; A rows and y_1 are contiguous (stride 8 B),
# so the inner loop is vectorized 4 doubles at a time in blocks of 16,
# with a scalar tail for n mod 16 remaining elements.
# ===========================================================================
    xor     %ebx, %ebx          # rbx = 8*i*n : byte offset of row i in A
    mov     %rdi, %r10          # r10 = row counter
.Lrow1:
    vxorpd  %ymm0, %ymm0, %ymm0     # 4 accumulators, 16 doubles per block
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    lea     (%r9,%rbx), %rax    # rax = &A[i*n]      (row base)
    mov     %r15, %rcx          # rcx = &y_1[0]      (restarts every row)
    mov     %rdi, %r11
    shr     $4, %r11            # number of full 16-double blocks
    je      .Ltail1
.Lvec1:
    vmovupd   (%rax), %ymm8
    vmovupd  32(%rax), %ymm9
    vmovupd  64(%rax), %ymm10
    vmovupd  96(%rax), %ymm11
    vmovupd   (%rcx), %ymm4
    vmovupd  32(%rcx), %ymm5
    vmovupd  64(%rcx), %ymm6
    vmovupd  96(%rcx), %ymm7
    vmulpd   %ymm4,  %ymm8,  %ymm8
    vmulpd   %ymm5,  %ymm9,  %ymm9
    vmulpd   %ymm6,  %ymm10, %ymm10
    vmulpd   %ymm7,  %ymm11, %ymm11
    vaddpd   %ymm8,  %ymm0,  %ymm0
    vaddpd   %ymm9,  %ymm1,  %ymm1
    vaddpd   %ymm10, %ymm2,  %ymm2
    vaddpd   %ymm11, %ymm3,  %ymm3
    add      $128, %rax
    add      $128, %rcx
    dec      %r11
    jne      .Lvec1
.Ltail1:
    vxorpd   %xmm8, %xmm8, %xmm8     # scalar accumulator for the tail
    mov      %rdi, %r11
    and      $15, %r11d
    je       .Lred1
.Lsc1:
    vmovsd   (%rax), %xmm4
    vmovsd   (%rcx), %xmm5
    vmulpd   %xmm5, %xmm4, %xmm4
    vaddsd   %xmm4, %xmm8, %xmm8
    add      $8, %rax
    add      $8, %rcx
    dec      %r11
    jne      .Lsc1
.Lred1:
    # horizontal reduction of the four 4-lane accumulators
    vaddpd       %ymm1, %ymm0, %ymm0
    vaddpd       %ymm3, %ymm2, %ymm2
    vaddpd       %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    # add the scalar-tail partial sum, the incoming x1[i], and store
    vaddsd       %xmm8, %xmm0, %xmm0
    vaddsd       (%rsi), %xmm0, %xmm0     # + x1[i]
    vmovsd       %xmm0, (%rsi)
    add          $8, %rsi                 # &x1[i+1]
    add          %r12, %rbx               # next A row base (8*n bytes)
    dec          %r10
    jne          .Lrow1

# ===========================================================================
# Part 2: x2[i] += sum_j A[j*n+i] * y_2[j]
# Columns of A are strided by 8*n bytes, so vectors of x2 elements are kept
# in accumulators and A is streamed row by row (sequential access):
# block of 32 i values (8 ymm accumulators) x inner loop over j,
# then a scalar tail for the remaining n mod 32 values of i.
# ===========================================================================
    xor     %ebx, %ebx          # rbx = 8*i0 : byte offset of block start
    mov     %rdi, %r8
    shr     $5, %r8             # number of full 32-wide i blocks
    je      .Ltail2
.Lblk2:
    vmovupd   (%r14,%rbx), %ymm0
    vmovupd  32(%r14,%rbx), %ymm1
    vmovupd  64(%r14,%rbx), %ymm2
    vmovupd  96(%r14,%rbx), %ymm3
    vmovupd 128(%r14,%rbx), %ymm4
    vmovupd 160(%r14,%rbx), %ymm5
    vmovupd 192(%r14,%rbx), %ymm6
    vmovupd 224(%r14,%rbx), %ymm7
    lea      (%r9,%rbx), %r11    # r11 = &A[0*n + i0]
    mov      %r13, %rcx          # rcx = &y_2[0]
    mov      %rdi, %r10          # j counter
.Lj2:
    vbroadcastsd   (%rcx), %ymm8      # broadcast y_2[j] once per row
    vmovupd        224(%r11), %ymm9
    vmulpd         %ymm9, %ymm8, %ymm9
    vaddpd         %ymm9, %ymm7, %ymm7
    vmovupd        192(%r11), %ymm9
    vmulpd         %ymm9, %ymm8, %ymm9
    vaddpd         %ymm9, %ymm6, %ymm6
    vmovupd        160(%r11), %ymm9
    vmulpd         %ymm9, %ymm8, %ymm9
    vaddpd         %ymm9, %ymm5, %ymm5
    vmovupd        128(%r11), %ymm9
    vmulpd         %ymm9, %ymm8, %ymm9
    vaddpd         %ymm9, %ymm4, %ymm4
    vmovupd         96(%r11), %ymm9
    vmulpd         %ymm9, %ymm8, %ymm9
    vaddpd         %ymm9, %ymm3, %ymm3
    vmovupd         64(%r11), %ymm9
    vmulpd         %ymm9, %ymm8, %ymm9
    vaddpd         %ymm9, %ymm2, %ymm2
    vmovupd         32(%r11), %ymm9
    vmulpd         %ymm9, %ymm8, %ymm9
    vaddpd         %ymm9, %ymm1, %ymm1
    vmovupd          (%r11), %ymm9
    vmulpd         %ymm9, %ymm8, %ymm9
    vaddpd         %ymm9, %ymm0, %ymm0
    add      %r12, %r11          # advance to next row of A (8*n bytes)
    add      $8, %rcx            # next y_2 element
    dec      %r10
    jne      .Lj2
    vmovupd %ymm0,   (%r14,%rbx)
    vmovupd %ymm1,  32(%r14,%rbx)
    vmovupd %ymm2,  64(%r14,%rbx)
    vmovupd %ymm3,  96(%r14,%rbx)
    vmovupd %ymm4, 128(%r14,%rbx)
    vmovupd %ymm5, 160(%r14,%rbx)
    vmovupd %ymm6, 192(%r14,%rbx)
    vmovupd %ymm7, 224(%r14,%rbx)
    add     $256, %rbx          # next block of 32 doubles
    dec     %r8
    jne     .Lblk2
.Ltail2:
    mov     %rdi, %r8
    and     $31, %r8d           # remaining i values (0..31)
    je      .Ldone
    # scalar fallback: for each remaining i walk down column i of A
.Lst2:
    vxorpd  %xmm0, %xmm0, %xmm0      # s = 0.0
    lea     (%r9,%rbx), %rax         # rax = &A[0*n + i]
    mov     %r13, %rcx               # rcx = &y_2[0]
    mov     %rdi, %r10               # j counter
.Lsj2:
    vmovsd   (%rcx), %xmm1           # y_2[j]
    vmovsd   (%rax), %xmm2           # A[j*n + i]
    vmulpd   %xmm2, %xmm1, %xmm2
    vaddsd   %xmm2, %xmm0, %xmm0
    add      %r12, %rax              # advance down the column (8*n bytes)
    add      $8, %rcx
    dec      %r10
    jne      .Lsj2
    vaddsd   (%r14,%rbx), %xmm0, %xmm0   # += incoming x2[i]
    vmovsd   %xmm0, (%r14,%rbx)
    add      $8, %rbx                    # next i
    dec      %r8
    jne      .Lst2
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   mvt, .-mvt
