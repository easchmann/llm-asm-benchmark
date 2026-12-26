#  cg:  iters steps of Conjugate Gradient for A x = b
#       A = 7-point Laplacian on an nx*ny*nz grid (zero Dirichlet BC)
#
#  point (i,j,k) lives at index (i*ny + j)*nz + k
#  work = | r (N) | p (N) | Ap (N) |

    .set NX_S,     0
    .set NY_S,     8
    .set NZ_S,    16
    .set IT_S,    24
    .set N_S,     32
    .set B_S,     40
    .set X_S,     48
    .set WORK_S,  56
    .set RR_S,    64
    .set ALPHA_S, 72
    .set BETA_S,  80
    .set RSRC_S,  96
    .set RDST_S, 104
    .set ARGW_S, 384        # work pointer argument after the prologue

    .section .rodata
    .align 32
.Lsixv:
    .double 6.0, 6.0, 6.0, 6.0
    .align 8
.Lsix:
    .double 6.0

    .text

# ------------------------------------------------------------------
# SEG_INIT : out[k] = 6*src[k]
#   %rsi = src pointer, %rdi = out pointer, %rcx = element count
#   clobbers %rcx,%rdx,%rsi,%rdi,%xmm0,%ymm0
# ------------------------------------------------------------------
    .macro SEG_INIT
        test %rcx, %rcx
        je   .Lie\@
        mov  %rcx, %rdx
        and  $3, %rdx
        shr  $2, %rcx
        je   .Lit\@
.Liv\@:
        vmovupd (%rsi), %ymm0
        vmulpd  .Lsixv(%rip), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        add  $32, %rsi
        add  $32, %rdi
        dec  %rcx
        jnz  .Liv\@
.Lit\@:
        test %rdx, %rdx
        je   .Lie\@
.Lis\@:
        vmovsd (%rsi), %xmm0
        vmulsd .Lsix(%rip), %xmm0, %xmm0
        vmovsd %xmm0, (%rdi)
        add  $8, %rsi
        add  $8, %rdi
        dec  %rdx
        jnz  .Lis\@
.Lie\@:
    .endm

# ------------------------------------------------------------------
# SEG_SUB : out[k] -= src[k]
#   %rsi = src, %rdi = out, %rcx = count
#   clobbers %rcx,%rdx,%rsi,%rdi,%xmm0/%ymm0,%xmm1/%ymm1
# ------------------------------------------------------------------
    .macro SEG_SUB
        test %rcx, %rcx
        je   .Lse\@
        mov  %rcx, %rdx
        and  $3, %rdx
        shr  $2, %rcx
        je   .Lst\@
.Lsv\@:
        vmovupd (%rdi), %ymm0
        vmovupd (%rsi), %ymm1
        vsubpd %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        add  $32, %rsi
        add  $32, %rdi
        dec  %rcx
        jnz  .Lsv\@
.Lst\@:
        test %rdx, %rdx
        je   .Lse\@
.Lss\@:
        vmovsd (%rdi), %xmm0
        vmovsd (%rsi), %xmm1
        vsubsd %xmm1, %xmm0, %xmm0
        vmovsd %xmm0, (%rdi)
        add  $8, %rsi
        add  $8, %rdi
        dec  %rdx
        jnz  .Lss\@
.Lse\@:
    .endm

# ------------------------------------------------------------------
# SEG_COPY : out[k] = src[k]
# ------------------------------------------------------------------
    .macro SEG_COPY
        test %rcx, %rcx
        je   .Lce\@
        mov  %rcx, %rdx
        and  $3, %rdx
        shr  $2, %rcx
        je   .Lct\@
.Lcv\@:
        vmovupd (%rsi), %ymm0
        vmovupd %ymm0, (%rdi)
        add  $32, %rsi
        add  $32, %rdi
        dec  %rcx
        jnz  .Lcv\@
.Lct\@:
        test %rdx, %rdx
        je   .Lce\@
.Lcs\@:
        vmovsd (%rsi), %xmm0
        vmovsd %xmm0, (%rdi)
        add  $8, %rsi
        add  $8, %rdi
        dec  %rdx
        jnz  .Lcs\@
.Lce\@:
    .endm

# ------------------------------------------------------------------
# SEG_AXADD : out[k] += coeff*src[k]      coeff in %ymm0
# ------------------------------------------------------------------
    .macro SEG_AXADD
        test %rcx, %rcx
        je   .Lae\@
        mov  %rcx, %rdx
        and  $3, %rdx
        shr  $2, %rcx
        je   .Lat\@
.Lav\@:
        vmovupd (%rdi), %ymm1
        vmovupd (%rsi), %ymm2
        vmulpd %ymm0, %ymm2, %ymm2
        vaddpd %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi)
        add  $32, %rsi
        add  $32, %rdi
        dec  %rcx
        jnz  .Lav\@
.Lat\@:
        test %rdx, %rdx
        je   .Lae\@
.Las\@:
        vmovsd (%rdi), %xmm1
        vmovsd (%rsi), %xmm2
        vmulsd %xmm0, %xmm2, %xmm2
        vaddsd %xmm2, %xmm1, %xmm1
        vmovsd %xmm1, (%rdi)
        add  $8, %rsi
        add  $8, %rdi
        dec  %rdx
        jnz  .Las\@
.Lae\@:
    .endm

# ------------------------------------------------------------------
# SEG_AXSUB : out[k] -= coeff*src[k]      coeff in %ymm0
# ------------------------------------------------------------------
    .macro SEG_AXSUB
        test %rcx, %rcx
        je   .Lde\@
        mov  %rcx, %rdx
        and  $3, %rdx
        shr  $2, %rcx
        je   .Ldt\@
.Ldv\@:
        vmovupd (%rdi), %ymm1
        vmovupd (%rsi), %ymm2
        vmulpd %ymm0, %ymm2, %ymm2
        vsubpd %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi)
        add  $32, %rsi
        add  $32, %rdi
        dec  %rcx
        jnz  .Ldv\@
.Ldt\@:
        test %rdx, %rdx
        je   .Lde\@
.Lds\@:
        vmovsd (%rdi), %xmm1
        vmovsd (%rsi), %xmm2
        vmulsd %xmm0, %xmm2, %xmm2
        vsubsd %xmm2, %xmm1, %xmm1
        vmovsd %xmm1, (%rdi)
        add  $8, %rsi
        add  $8, %rdi
        dec  %rdx
        jnz  .Lds\@
.Lde\@:
    .endm

# ------------------------------------------------------------------
# SEG_MULADD3 : dst[k] = a[k] + coeff*b[k]
#   %rsi = a, %rax = b, %rdi = dst, %rcx = count, coeff in %ymm0
# ------------------------------------------------------------------
    .macro SEG_MULADD3
        test %rcx, %rcx
        je   .Lme\@
        mov  %rcx, %rdx
        and  $3, %rdx
        shr  $2, %rcx
        je   .Lmt\@
.Lmv\@:
        vmovupd (%rsi), %ymm1
        vmovupd (%rax), %ymm2
        vmulpd %ymm0, %ymm2, %ymm2
        vaddpd %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi)
        add  $32, %rsi
        add  $32, %rax
        add  $32, %rdi
        dec  %rcx
        jnz  .Lmv\@
.Lmt\@:
        test %rdx, %rdx
        je   .Lme\@
.Lms\@:
        vmovsd (%rsi), %xmm1
        vmovsd (%rax), %xmm2
        vmulsd %xmm0, %xmm2, %xmm2
        vaddsd %xmm2, %xmm1, %xmm1
        vmovsd %xmm1, (%rdi)
        add  $8, %rsi
        add  $8, %rax
        add  $8, %rdi
        dec  %rdx
        jnz  .Lms\@
.Lme\@:
    .endm

# ------------------------------------------------------------------
# DOT : %xmm0 = sum_k a[k]*b[k]
#   %rsi = a, %rdi = b, %rcx = count
# ------------------------------------------------------------------
    .macro DOT
        vpxor %ymm1, %ymm1, %ymm1
        vpxor %xmm5, %xmm5, %xmm5
        test %rcx, %rcx
        je   .Loe\@
        mov  %rcx, %rdx
        and  $3, %rdx
        shr  $2, %rcx
        je   .Lot\@
.Lov\@:
        vmovupd (%rsi), %ymm2
        vmovupd (%rdi), %ymm3
        vmulpd %ymm3, %ymm2, %ymm2
        vaddpd %ymm2, %ymm1, %ymm1
        add  $32, %rsi
        add  $32, %rdi
        dec  %rcx
        jnz  .Lov\@
.Lot\@:
        test %rdx, %rdx
        je   .Loe\@
.Los\@:
        vmovsd (%rsi), %xmm2
        vmovsd (%rdi), %xmm3
        vmulsd %xmm3, %xmm2, %xmm2
        vaddsd %xmm2, %xmm5, %xmm5
        add  $8, %rsi
        add  $8, %rdi
        dec  %rdx
        jnz  .Los\@
.Loe\@:
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1
        vaddsd  %xmm5, %xmm1, %xmm0
    .endm

# ------------------------------------------------------------------
# LAPLACIAN : dst = A src
#   %rsi = source array base, %rdi = destination array base
#   requires %rbp = row bytes (nz*8), %rbx = plane bytes (ny*nz*8)
#   clobbers %rax,%rcx,%rdx,%rsi,%rdi,%r10,%r11 and vector registers
# ------------------------------------------------------------------
    .macro LAPLACIAN
        xor %r10, %r10
.Lli\@:
        cmp NX_S(%rsp), %r10
        jae .Lle\@
        xor %r11, %r11
.Llj\@:
        cmp NY_S(%rsp), %r11
        jae .Lljf\@

        mov %rsi, RSRC_S(%rsp)
        mov %rdi, RDST_S(%rsp)

        # out = 6 * cur
        mov NZ_S(%rsp), %rcx
        SEG_INIT

        # out[k] -= cur[k-1]   (k >= 1)
        mov RSRC_S(%rsp), %rsi
        mov RDST_S(%rsp), %rdi
        add $8, %rdi
        mov NZ_S(%rsp), %rcx
        dec %rcx
        SEG_SUB

        # out[k] -= cur[k+1]   (k <= nz-2)
        mov RSRC_S(%rsp), %rsi
        add $8, %rsi
        mov RDST_S(%rsp), %rdi
        mov NZ_S(%rsp), %rcx
        dec %rcx
        SEG_SUB

        # out -= u[i-1,j,:]
        test %r10, %r10
        je  .Lskip0\@
        mov RSRC_S(%rsp), %rsi
        sub %rbx, %rsi
        mov RDST_S(%rsp), %rdi
        mov NZ_S(%rsp), %rcx
        SEG_SUB
.Lskip0\@:

        # out -= u[i+1,j,:]
        mov %r10, %rax
        inc %rax
        cmp NX_S(%rsp), %rax
        jae .Lskip1\@
        mov RSRC_S(%rsp), %rsi
        add %rbx, %rsi
        mov RDST_S(%rsp), %rdi
        mov NZ_S(%rsp), %rcx
        SEG_SUB
.Lskip1\@:

        # out -= u[i,j-1,:]
        test %r11, %r11
        je  .Lskip2\@
        mov RSRC_S(%rsp), %rsi
        sub %rbp, %rsi
        mov RDST_S(%rsp), %rdi
        mov NZ_S(%rsp), %rcx
        SEG_SUB
.Lskip2\@:

        # out -= u[i,j+1,:]
        mov %r11, %rax
        inc %rax
        cmp NY_S(%rsp), %rax
        jae .Lskip3\@
        mov RSRC_S(%rsp), %rsi
        add %rbp, %rsi
        mov RDST_S(%rsp), %rdi
        mov NZ_S(%rsp), %rcx
        SEG_SUB
.Lskip3\@:

        # next row
        mov RSRC_S(%rsp), %rsi
        mov RDST_S(%rsp), %rdi
        add %rbp, %rsi
        add %rbp, %rdi
        inc %r11
        jmp .Llj\@
.Lljf\@:
        inc %r10
        jmp .Lli\@
.Lle\@:
    .endm

# ------------------------------------------------------------------
    .globl cg
    .type cg, @function
    .p2align 4
cg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $328, %rsp

    # save arguments
    mov %rdi, NX_S(%rsp)          # nx
    mov %rsi, NY_S(%rsp)          # ny
    mov %rdx, NZ_S(%rsp)          # nz
    mov %rcx, IT_S(%rsp)          # iters
    mov %r8,  B_S(%rsp)           # b
    mov %r9,  X_S(%rsp)           # x
    mov ARGW_S(%rsp), %rax
    mov %rax, WORK_S(%rsp)        # work

    # derived sizes
    mov NZ_S(%rsp), %rbp
    shl $3, %rbp                  # %rbp = row bytes
    mov NY_S(%rsp), %rbx
    imul %rbp, %rbx               # %rbx = plane bytes

    mov NX_S(%rsp), %rax
    imul NY_S(%rsp), %rax
    imul NZ_S(%rsp), %rax
    mov %rax, N_S(%rsp)           # N = nx*ny*nz

    # work layout: r | p | ap
    mov WORK_S(%rsp), %r12        # r
    mov N_S(%rsp), %rax
    lea (%r12, %rax, 8), %r13     # p
    lea (%r13, %rax, 8), %r14     # ap
    mov X_S(%rsp), %r15           # x

    # ap = A x
    mov %r15, %rsi
    mov %r14, %rdi
    LAPLACIAN

    # r = b - A x
    mov B_S(%rsp), %rsi
    mov %r12, %rdi
    mov N_S(%rsp), %rcx
    SEG_COPY
    mov %r14, %rsi
    mov %r12, %rdi
    mov N_S(%rsp), %rcx
    SEG_SUB

    # p = r
    mov %r12, %rsi
    mov %r13, %rdi
    mov N_S(%rsp), %rcx
    SEG_COPY

    # rr = r . r
    mov %r12, %rsi
    mov %r12, %rdi
    mov N_S(%rsp), %rcx
    DOT
    vmovsd %xmm0, RR_S(%rsp)

.Liter:
    cmpq $0, IT_S(%rsp)
    je   .Ldone

    # ap = A p
    mov %r13, %rsi
    mov %r14, %rdi
    LAPLACIAN

    # pAp = p . ap ; alpha = rr / pAp
    mov %r13, %rsi
    mov %r14, %rdi
    mov N_S(%rsp), %rcx
    DOT
    vmovsd RR_S(%rsp), %xmm1
    vdivsd %xmm0, %xmm1, %xmm2
    vmovsd %xmm2, ALPHA_S(%rsp)

    # x += alpha * p
    vbroadcastsd ALPHA_S(%rsp), %ymm0
    mov %r13, %rsi
    mov %r15, %rdi
    mov N_S(%rsp), %rcx
    SEG_AXADD

    # r -= alpha * ap
    vbroadcastsd ALPHA_S(%rsp), %ymm0
    mov %r14, %rsi
    mov %r12, %rdi
    mov N_S(%rsp), %rcx
    SEG_AXSUB

    # rrnew = r . r ; beta = rrnew / rr ; rr = rrnew
    mov %r12, %rsi
    mov %r12, %rdi
    mov N_S(%rsp), %rcx
    DOT
    vmovsd RR_S(%rsp), %xmm1
    vdivsd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, BETA_S(%rsp)
    vmovsd %xmm0, RR_S(%rsp)

    # p = r + beta * p
    vbroadcastsd BETA_S(%rsp), %ymm0
    mov %r12, %rsi
    mov %r13, %rax
    mov %r13, %rdi
    mov N_S(%rsp), %rcx
    SEG_MULADD3

    decq IT_S(%rsp)
    jmp .Liter

.Ldone:
    vmovsd RR_S(%rsp), %xmm0
    addq $328, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size cg, .-cg
