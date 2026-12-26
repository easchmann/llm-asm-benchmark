# ---------------------------------------------------------------------------
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Computes: y[i] = alpha * (A*x)[i] + beta * (B*x)[i]
#
# System V register map on entry:
#   n     -> rdi      alpha -> xmm0
#   A     -> rsi      beta  -> xmm1
#   B     -> rdx      tmp   -> rcx
#   x     -> 8(%rsp)  (7th argument, on the stack)
#   y     -> 16(%rsp) (8th argument, on the stack)
#
# Strategy:
#   Phase 1: tmp[i] = dot(A row i, x)          (4-wide FMA, two accumulators)
#   Phase 2: y[i]   = alpha*tmp[i] + beta*dot(B row i, x)
# ---------------------------------------------------------------------------
        .text
        .globl  gesummv
        .p2align 4
gesummv:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $32, %rsp               # scratch: alpha, beta, saved tmp base

# After 5 pushes + sub 32, rsp = entry_rsp - 72, so the stack arguments are:
#   x at entry_rsp +  8 = 80(%rsp)
#   y at entry_rsp + 16 = 88(%rsp)
        mov     80(%rsp), %r14          # r14 = x
        mov     88(%rsp), %r9           # r9  = y (walking output pointer)

        vmovsd  %xmm0, (%rsp)           # save alpha
        vmovsd  %xmm1, 8(%rsp)          # save beta

        mov     %rdi, %rbx              # rbx = n
        mov     %rsi, %r12              # r12 = A
        mov     %rdx, %r13              # r13 = B
        mov     %rcx, %r15              # r15 = tmp (walking pointer)
        mov     %r15, 16(%rsp)          # save tmp base for phase 2
        lea     (,%rbx,8), %r10         # r10 = n*8 (row stride in bytes)

# ===================== Phase 1: tmp[i] = dot(A row i, x) =================
        mov     %r12, %r11              # r11 = current row of A
        xor     %edi, %edi              # rdi = row index i
.Lp1_row:
        vxorpd  %ymm0, %ymm0, %ymm0     # acc0
        vxorpd  %ymm1, %ymm1, %ymm1     # acc1 (breaks dependency chain)
        xor     %eax, %eax              # rax = byte offset in row
        mov     %r10, %rcx
        and     $-64, %rcx              # bytes covered by 8-wide loop
.Lp1_vec8:
        vmovupd (%r11,%rax), %ymm2
        vmovupd (%r14,%rax), %ymm3
        vfmadd231pd %ymm3, %ymm2, %ymm0 # acc0 += row*x
        vmovupd 32(%r11,%rax), %ymm2
        vmovupd 32(%r14,%rax), %ymm3
        vfmadd231pd %ymm3, %ymm2, %ymm1 # acc1 += row*x
        add     $64, %rax
        cmp     %rcx, %rax
        jb      .Lp1_vec8
        mov     %r10, %rdx
        and     $-32, %rdx              # bytes covered by 4-wide loop
        cmp     %rdx, %rax
        jae     .Lp1_tail4
        cmp     %rcx, %rax
        je      .Lp1_tail4
.Lp1_vec4:
        vmovupd (%r11,%rax), %ymm2
        vmovupd (%r14,%rax), %ymm3
        vfmadd231pd %ymm3, %ymm2, %ymm0
        add     $32, %rax
        cmp     %rdx, %rax
        jb      .Lp1_vec4
.Lp1_tail4:
        cmp     %r10, %rax
        jae     .Lp1_hsum
.Lp1_scalar:
        vmovsd  (%r11,%rax), %xmm2
        vmovsd  (%r14,%rax), %xmm3
        vfmadd231sd %xmm3, %xmm2, %xmm0 # adds into lane 0, total unchanged
        add     $8, %rax
        cmp     %r10, %rax
        jb      .Lp1_scalar
.Lp1_hsum:
        vaddpd  %ymm1, %ymm0, %ymm0     # combine the two accumulators
        vhaddpd %ymm0, %ymm0, %ymm0     # lane0 = a0+a1, lane2 = a2+a3
        vextractf128 $1, %ymm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     # low lane = full horizontal sum
        vmovsd  %xmm0, (%r15)
        add     $8, %r15
        add     %r10, %r11              # advance to next row of A
        inc     %rdi
        cmp     %rbx, %rdi
        jb      .Lp1_row

# ============ Phase 2: y[i] = alpha*tmp[i] + beta*dot(B row i, x) =========
        vmovsd  (%rsp), %xmm4           # xmm4 = alpha
        vmovsd  8(%rsp), %xmm5          # xmm5 = beta
        mov     16(%rsp), %r15          # restart tmp at index 0
        mov     %r13, %r11              # r11 = current row of B
        xor     %edi, %edi
.Lp2_row:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xor     %eax, %eax
        mov     %r10, %rcx
        and     $-64, %rcx
.Lp2_vec8:
        vmovupd (%r11,%rax), %ymm2
        vmovupd (%r14,%rax), %ymm3
        vfmadd231pd %ymm3, %ymm2, %ymm0
        vmovupd 32(%r11,%rax), %ymm2
        vmovupd 32(%r14,%rax), %ymm3
        vfmadd231pd %ymm3, %ymm2, %ymm1
        add     $64, %rax
        cmp     %rcx, %rax
        jb      .Lp2_vec8
        mov     %r10, %rdx
        and     $-32, %rdx
        cmp     %rdx, %rax
        jae     .Lp2_tail4
        cmp     %rcx, %rax
        je      .Lp2_tail4
.Lp2_vec4:
        vmovupd (%r11,%rax), %ymm2
        vmovupd (%r14,%rax), %ymm3
        vfmadd231pd %ymm3, %ymm2, %ymm0
        add     $32, %rax
        cmp     %rdx, %rax
        jb      .Lp2_vec4
.Lp2_tail4:
        cmp     %r10, %rax
        jae     .Lp2_hsum
.Lp2_scalar:
        vmovsd  (%r11,%rax), %xmm2
        vmovsd  (%r14,%rax), %xmm3
        vfmadd231sd %xmm3, %xmm2, %xmm0
        add     $8, %rax
        cmp     %r10, %rax
        jb      .Lp2_scalar
.Lp2_hsum:
        vaddpd  %ymm1, %ymm0, %ymm0     # combine the two accumulators
        vhaddpd %ymm0, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = dot(B row i, x)
        vmovsd  (%r15), %xmm2           # xmm2 = tmp[i]
        vmulsd  %xmm4, %xmm2, %xmm2     # xmm2 = alpha * tmp[i]
        vfmadd231sd %xmm5, %xmm0, %xmm2 # xmm2 += beta * dot
        vmovsd  %xmm2, (%r9)
        add     $8, %r15
        add     $8, %r9
        add     %r10, %r11              # advance to next row of B
        inc     %rdi
        cmp     %rbx, %rdi
        jb      .Lp2_row

        add     $32, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        vzeroupper
        ret
