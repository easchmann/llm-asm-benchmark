# x86-64 (SysV) implementation of:
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# Conjugate gradient for the 7-point Laplacian on an nx x ny x nz grid
# with zero Dirichlet boundary conditions.

    .section .rodata
    .align 8
.LC6:
    .double 6.0

    .section .text
    .globl cg
    .type cg,@function

# ---------------------------------------------------------------------
# cg: main entry point
#
# Persistent (callee-saved) registers used across the whole function:
#   rbx = X   (pointer to x, the solution vector, in/out)
#   r12 = R   (pointer to r array, inside 'work')
#   r13 = P   (pointer to p array, inside 'work')
#   r14 = AP  (pointer to A*p scratch array, inside 'work')
#   r15 = iters (countdown)
#
# Stack locals (relative to rbp), valid for the whole function:
#   -48  nx
#   -56  ny
#   -64  nz
#   -72  n     = nx*ny*nz
#   -80  nyz   = ny*nz
#   -88  B     (pointer to b)
#   -96  rr    (current r^T r, double)
#  -128  nx_m1 = nx-1
#  -136  ny_m1 = ny-1
#  -144  nz_m1 = nz-1
# ---------------------------------------------------------------------
cg:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $160, %rsp

    # stash incoming args (rdi=nx,rsi=ny,rdx=nz,rcx=iters,r8=b,r9=x)
    mov  %r8,  -88(%rbp)      # B = b
    mov  %r9,  %rbx            # X = x
    mov  %rcx, %r15            # iters
    mov  %rdi, -48(%rbp)       # nx
    mov  %rsi, -56(%rbp)       # ny
    mov  %rdx, -64(%rbp)       # nz

    # n = nx*ny*nz
    mov  %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov  %rax, -72(%rbp)

    # nyz = ny*nz
    mov  %rsi, %rcx
    imul %rdx, %rcx
    mov  %rcx, -80(%rbp)

    # nx_m1, ny_m1, nz_m1
    lea  -1(%rdi), %r8
    mov  %r8, -128(%rbp)
    lea  -1(%rsi), %r8
    mov  %r8, -136(%rbp)
    lea  -1(%rdx), %r8
    mov  %r8, -144(%rbp)

    # R,P,AP pointers into work
    mov  16(%rbp), %r10        # work (7th argument, on stack)
    mov  %r10, %r12             # R = work
    lea  (%r10,%rax,8), %r13    # P = work + n
    lea  (%r13,%rax,8), %r14    # AP = P + n

    # AP = A * X   (initial residual computation)
    mov  %rbx, %rdi
    mov  %r14, %rsi
    call matvec_internal

    # R = B - AP ;  P = R
    call initrp_internal

    # rr = dot(R,R)
    mov  %r12, %rdi
    mov  %r12, %rsi
    call dot_internal
    movsd %xmm0, -96(%rbp)

    test %r15, %r15
    jle  .Lreturn

.Lmainloop:
    # AP = A*P
    mov  %r13, %rdi
    mov  %r14, %rsi
    call matvec_internal

    # pAp = dot(P,AP) ; alpha = rr / pAp
    mov  %r13, %rdi
    mov  %r14, %rsi
    call dot_internal
    movsd %xmm0, %xmm1          # xmm1 = pAp
    movsd -96(%rbp), %xmm0       # xmm0 = rr
    divsd %xmm1, %xmm0           # xmm0 = alpha

    # X += alpha*P ; R -= alpha*AP
    call update1_internal

    # rrnew = dot(R,R)
    mov  %r12, %rdi
    mov  %r12, %rsi
    call dot_internal
    movsd -96(%rbp), %xmm1       # xmm1 = rr (old)
    movsd %xmm0, %xmm2           # xmm2 = rrnew (keep a copy)
    divsd %xmm1, %xmm0           # xmm0 = beta = rrnew / rr
    movsd %xmm2, -96(%rbp)       # rr = rrnew

    # P = R + beta*P
    call pupdate_internal

    dec  %r15
    jnz  .Lmainloop

.Lreturn:
    movsd -96(%rbp), %xmm0
    add  $160, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size cg, .-cg

# ---------------------------------------------------------------------
# matvec_internal: dst = A * src  (7-point Laplacian, zero Dirichlet)
# in:  rdi = src pointer, rsi = dst pointer
# scratch: rax,rcx,rdx (i,j,k), r8,r9 (temps), r10 (nyz*8), r11 (nz*8)
# does not touch rbx, r12-r15, rbp
# ---------------------------------------------------------------------
matvec_internal:
    mov  -80(%rbp), %r10        # nyz
    shl  $3, %r10                 # nyzB (bytes)
    mov  -64(%rbp), %r11        # nz
    shl  $3, %r11                 # nzB (bytes)
    xor  %rax, %rax               # i = 0
.Lmv_i:
    cmp  -48(%rbp), %rax
    jge  .Lmv_i_done
    xor  %rcx, %rcx                # j = 0
.Lmv_j:
    cmp  -56(%rbp), %rcx
    jge  .Lmv_j_done
    xor  %rdx, %rdx                 # k = 0
.Lmv_k:
    cmp  -64(%rbp), %rdx
    jge  .Lmv_k_done

    movsd (%rdi), %xmm0
    mulsd .LC6(%rip), %xmm0

    # top neighbor (i-1)
    test %rax, %rax
    jz   .Lmv_no_top
    mov  %rdi, %r8
    sub  %r10, %r8
    movsd (%r8), %xmm1
    subsd %xmm1, %xmm0
.Lmv_no_top:
    # bottom neighbor (i+1)
    cmp  -128(%rbp), %rax
    je   .Lmv_no_bottom
    movsd (%rdi,%r10,1), %xmm1
    subsd %xmm1, %xmm0
.Lmv_no_bottom:
    # left neighbor (j-1)
    test %rcx, %rcx
    jz   .Lmv_no_left
    mov  %rdi, %r9
    sub  %r11, %r9
    movsd (%r9), %xmm1
    subsd %xmm1, %xmm0
.Lmv_no_left:
    # right neighbor (j+1)
    cmp  -136(%rbp), %rcx
    je   .Lmv_no_right
    movsd (%rdi,%r11,1), %xmm1
    subsd %xmm1, %xmm0
.Lmv_no_right:
    # front neighbor (k-1)
    test %rdx, %rdx
    jz   .Lmv_no_front
    movsd -8(%rdi), %xmm1
    subsd %xmm1, %xmm0
.Lmv_no_front:
    # back neighbor (k+1)
    cmp  -144(%rbp), %rdx
    je   .Lmv_no_back
    movsd 8(%rdi), %xmm1
    subsd %xmm1, %xmm0
.Lmv_no_back:

    movsd %xmm0, (%rsi)

    add  $8, %rdi
    add  $8, %rsi
    inc  %rdx
    jmp  .Lmv_k

.Lmv_k_done:
    inc  %rcx
    jmp  .Lmv_j

.Lmv_j_done:
    inc  %rax
    jmp  .Lmv_i

.Lmv_i_done:
    ret

# ---------------------------------------------------------------------
# dot_internal: returns sum_i A[i]*B[i] in xmm0
# in: rdi = A pointer, rsi = B pointer ; uses n from -72(%rbp)
# scratch: rcx, rdx, xmm0, xmm1, xmm2
# ---------------------------------------------------------------------
dot_internal:
    mov  -72(%rbp), %rdx
    xorps %xmm0, %xmm0
    xor  %rcx, %rcx
.Ldot_loop:
    cmp  %rdx, %rcx
    jge  .Ldot_done
    movsd (%rdi,%rcx,8), %xmm1
    movsd (%rsi,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc  %rcx
    jmp  .Ldot_loop
.Ldot_done:
    ret

# ---------------------------------------------------------------------
# update1_internal: X[i] += alpha*P[i] ; R[i] -= alpha*AP[i]
# in: xmm0 = alpha ; uses rbx=X, r12=R, r13=P, r14=AP, n from -72(%rbp)
# scratch: rcx, rdx, xmm1, xmm2
# ---------------------------------------------------------------------
update1_internal:
    mov  -72(%rbp), %rdx
    xor  %rcx, %rcx
.Lu1_loop:
    cmp  %rdx, %rcx
    jge  .Lu1_done
    movsd (%r13,%rcx,8), %xmm1    # P[i]
    mulsd %xmm0, %xmm1              # alpha*P[i]
    movsd (%rbx,%rcx,8), %xmm2    # X[i]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rbx,%rcx,8)

    movsd (%r14,%rcx,8), %xmm1    # AP[i]
    mulsd %xmm0, %xmm1              # alpha*AP[i]
    movsd (%r12,%rcx,8), %xmm2    # R[i]
    subsd %xmm1, %xmm2
    movsd %xmm2, (%r12,%rcx,8)

    inc  %rcx
    jmp  .Lu1_loop
.Lu1_done:
    ret

# ---------------------------------------------------------------------
# pupdate_internal: P[i] = R[i] + beta*P[i]
# in: xmm0 = beta ; uses r12=R, r13=P, n from -72(%rbp)
# scratch: rcx, rdx, xmm1, xmm2
# ---------------------------------------------------------------------
pupdate_internal:
    mov  -72(%rbp), %rdx
    xor  %rcx, %rcx
.Lpu_loop:
    cmp  %rdx, %rcx
    jge  .Lpu_done
    movsd (%r13,%rcx,8), %xmm1    # P[i]
    mulsd %xmm0, %xmm1              # beta*P[i]
    movsd (%r12,%rcx,8), %xmm2    # R[i]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r13,%rcx,8)

    inc  %rcx
    jmp  .Lpu_loop
.Lpu_done:
    ret

# ---------------------------------------------------------------------
# initrp_internal: R[i] = B[i] - AP[i] ; P[i] = R[i]
# uses r12=R, r13=P, r14=AP, B at -88(%rbp), n from -72(%rbp)
# scratch: r8, rcx, rdx, xmm1, xmm2
# ---------------------------------------------------------------------
initrp_internal:
    mov  -72(%rbp), %rdx
    mov  -88(%rbp), %r8         # B
    xor  %rcx, %rcx
.Lir_loop:
    cmp  %rdx, %rcx
    jge  .Lir_done
    movsd (%r8,%rcx,8), %xmm1     # B[i]
    movsd (%r14,%rcx,8), %xmm2    # AP[i] (= A*x0)
    subsd %xmm2, %xmm1
    movsd %xmm1, (%r12,%rcx,8)     # R[i]
    movsd %xmm1, (%r13,%rcx,8)     # P[i]

    inc  %rcx
    jmp  .Lir_loop
.Lir_done:
    ret
