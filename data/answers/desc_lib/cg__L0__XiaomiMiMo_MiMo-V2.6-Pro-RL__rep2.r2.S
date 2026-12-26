# x86-64 (GNU assembler, AT&T syntax, System V AMD64 ABI, Linux)
#
#   double cg(long nx, long ny, long nz, long iters,
#             const double *b, double *x, double *work);
#
# b and x hold nx*ny*nz doubles; point (i,j,k) is at index (i*ny + j)*nz + k.
# work holds 3*nx*ny*nz scratch doubles: r = work, p = work + n, q = work + 2*n
# with n = nx*ny*nz.  No external calls are made.

    .text

# =====================================================================
# .Ldot(n, a, b) -> xmm0
#   rdi = n (number of doubles), rsi = a, rdx = b
#   result = sum_i a[i]*b[i]   (sequential, matches the C reference)
# Clobbers: rax, rcx, rdx, rsi, rdi, xmm0..xmm2
# =====================================================================
    .p2align 4
.Ldot:
    xorps %xmm0, %xmm0
    xorq  %rcx, %rcx
    testq %rdi, %rdi
    jle   .Ldot_done
.Ldot_loop:
    movsd (%rsi,%rcx,8), %xmm1
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq  %rcx
    cmpq  %rdi, %rcx
    jl    .Ldot_loop
.Ldot_done:
    ret


# =====================================================================
# .Lapply(nx, ny, nz, u, v)
#   rdi = nx, rsi = ny, rdx = nz, rcx = u, r8 = v
# Straightforward transcription of the C apply(); index c runs in order
# (i,j,k) and the source/destination pointers simply walk the arrays.
# Preserves rbx, rbp, r12..r15 as required by the caller.
# Clobbers: rax, rcx, rdx, rsi, rdi, r8..r11, xmm0, xmm1
# =====================================================================
    .p2align 4
.Lapply:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %rbx          # nx
    movq  %rsi, %rbp          # ny
    movq  %rdx, %r12          # nz
    movq  %rcx, %r15          # u : walking source pointer
    movq  %r8 , %rdx          # v : walking destination pointer

    # i-stride = ny*nz*8 bytes
    movq  %rbp, %r13
    imulq %r12, %r13
    shlq  $3, %r13            # +nyz*8
    movq  %r13, %rcx
    negq  %rcx                # -nyz*8

    # j-stride = nz*8 bytes
    movq  %r12, %r14
    shlq  $3, %r14            # +nz*8
    movq  %r14, %r8
    negq  %r8                 # -nz*8

    xorq  %r11, %r11          # i = 0
.Lap_i:
    xorq  %r10, %r10          # j = 0
.Lap_j:
    xorq  %r9 , %r9           # k = 0
.Lap_k:
    movsd (%r15), %xmm0
    mulsd .LCsix(%rip), %xmm0        # s = 6.0 * u[c]

    # if (i > 0)  s -= u[c - ny*nz]
    testq %r11, %r11
    jz    .Lap_no_im
    movsd (%r15,%rcx), %xmm1
    subsd %xmm1, %xmm0
.Lap_no_im:

    # if (i < nx-1) s -= u[c + ny*nz]
    leaq  -1(%rbx), %rax
    cmpq  %rax, %r11
    jge   .Lap_no_ip
    movsd (%r15,%r13), %xmm1
    subsd %xmm1, %xmm0
.Lap_no_ip:

    # if (j > 0)    s -= u[c - nz]
    testq %r10, %r10
    jz    .Lap_no_jm
    movsd (%r15,%r8), %xmm1
    subsd %xmm1, %xmm0
.Lap_no_jm:

    # if (j < ny-1) s -= u[c + nz]
    leaq  -1(%rbp), %rax
    cmpq  %rax, %r10
    jge   .Lap_no_jp
    movsd (%r15,%r14), %xmm1
    subsd %xmm1, %xmm0
.Lap_no_jp:

    # if (k > 0)    s -= u[c - 1]
    testq %r9, %r9
    jz    .Lap_no_km
    movsd -8(%r15), %xmm1
    subsd %xmm1, %xmm0
.Lap_no_km:

    # if (k < nz-1) s -= u[c + 1]
    leaq  -1(%r12), %rax
    cmpq  %rax, %r9
    jge   .Lap_no_kp
    movsd 8(%r15), %xmm1
    subsd %xmm1, %xmm0
.Lap_no_kp:

    movsd %xmm0, (%rdx)               # v[c] = s

    addq  $8, %r15                    # advance to c+1
    addq  $8, %rdx
    incq  %r9
    cmpq  %r12, %r9
    jl    .Lap_k

    incq  %r10
    cmpq  %rbp, %r10
    jl    .Lap_j

    incq  %r11
    cmpq  %rbx, %r11
    jl    .Lap_i

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret


# =====================================================================
# double cg(nx, ny, nz, iters, b, x, work)
#   rdi = nx, rsi = ny, rdx = nz, rcx = iters, r8 = b, r9 = x
#   work (7th argument) is at 160(%rsp) inside the frame below.
#
# Frame layout:
#       0(%rsp) nx        8(%rsp) ny       16(%rsp) nz
#      24(%rsp) iters    32(%rsp) b        40(%rsp) x
#      48(%rsp) n        56(%rsp) r        64(%rsp) p
#      72(%rsp) q        80(%rsp) rr       88(%rsp) alpha/beta
#      96..103           spare
# =====================================================================
    .p2align 4
    .globl cg
    .type cg, @function
cg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $104, %rsp

    movq  %rdi,  0(%rsp)              # nx
    movq  %rsi,  8(%rsp)              # ny
    movq  %rdx, 16(%rsp)              # nz
    movq  %rcx, 24(%rsp)              # iters
    movq  %r8 , 32(%rsp)              # b
    movq  %r9 , 40(%rsp)              # x

    # n = nx*ny*nz
    movq  %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq  %rax, 48(%rsp)              # n

    # r = work ; p = work + n ; q = work + 2*n
    movq  160(%rsp), %rcx             # work (7th argument)
    movq  %rcx, 56(%rsp)              # r
    leaq  (%rcx,%rax,8), %rdx
    movq  %rdx, 64(%rsp)              # p
    leaq  (%rdx,%rax,8), %rsi
    movq  %rsi, 72(%rsp)              # q

    # ---------- apply(nx, ny, nz, x, q) ----------
    movq   0(%rsp), %rdi
    movq   8(%rsp), %rsi
    movq  16(%rsp), %rdx
    movq  40(%rsp), %rcx              # u = x
    movq  72(%rsp), %r8               # v = q
    call  .Lapply

    # ---------- r[i] = b[i] - q[i] ; p[i] = r[i] ----------
    movq  32(%rsp), %r8               # b
    movq  72(%rsp), %r9               # q
    movq  56(%rsp), %r10              # r
    movq  64(%rsp), %r11              # p
    movq  48(%rsp), %rdi              # n
    xorq  %rsi, %rsi
.Lcg_init:
    cmpq  %rdi, %rsi
    jge   .Lcg_init_done
    movsd (%r8), %xmm0
    subsd (%r9), %xmm0                # b[i] - q[i]
    movsd %xmm0, (%r10)
    movsd %xmm0, (%r11)
    addq  $8, %r8
    addq  $8, %r9
    addq  $8, %r10
    addq  $8, %r11
    incq  %rsi
    jmp   .Lcg_init
.Lcg_init_done:

    # ---------- rr = dot(n, r, r) ----------
    movq  48(%rsp), %rdi
    movq  56(%rsp), %rsi
    movq  %rsi, %rdx
    call  .Ldot
    movsd %xmm0, 80(%rsp)             # rr

    movq  24(%rsp), %rbx              # iters remaining
.Lcg_iter:
    testq %rbx, %rbx
    jz    .Lcg_done
    decq  %rbx

    # ---------- apply(nx, ny, nz, p, q) ----------
    movq   0(%rsp), %rdi
    movq   8(%rsp), %rsi
    movq  16(%rsp), %rdx
    movq  64(%rsp), %rcx              # u = p
    movq  72(%rsp), %r8               # v = q
    call  .Lapply

    # ---------- alpha = rr / dot(n, p, q) ----------
    movq  48(%rsp), %rdi
    movq  64(%rsp), %rsi
    movq  72(%rsp), %rdx
    call  .Ldot
    movsd 80(%rsp), %xmm1             # rr
    divsd  %xmm0, %xmm1               # alpha = rr / denom
    movsd  %xmm1, 88(%rsp)

    # ---------- x[i] += alpha*p[i] ; r[i] -= alpha*q[i] ----------
    movq  40(%rsp), %r8               # x
    movq  64(%rsp), %r9               # p
    movq  56(%rsp), %r10              # r
    movq  72(%rsp), %r11              # q
    movq  48(%rsp), %rdi
    xorq  %rsi, %rsi
.Lcg_up1:
    cmpq  %rdi, %rsi
    jge   .Lcg_up1_done
    movsd 88(%rsp), %xmm2             # alpha
    mulsd (%r9), %xmm2                # alpha * p[i]
    movsd (%r8), %xmm0                # x[i]
    addsd %xmm2, %xmm0                # x[i] + alpha*p[i]
    movsd %xmm0, (%r8)
    movsd 88(%rsp), %xmm2             # alpha
    mulsd (%r11), %xmm2               # alpha * q[i]
    movsd (%r10), %xmm0               # r[i]
    subsd %xmm2, %xmm0                # r[i] - alpha*q[i]
    movsd %xmm0, (%r10)
    addq  $8, %r8
    addq  $8, %r9
    addq  $8, %r10
    addq  $8, %r11
    incq  %rsi
    jmp   .Lcg_up1
.Lcg_up1_done:

    # ---------- rr_new = dot(n, r, r) ; beta = rr_new / rr ----------
    movq  48(%rsp), %rdi
    movq  56(%rsp), %rsi
    movq  %rsi, %rdx
    call  .Ldot                       # xmm0 = rr_new
    movsd 80(%rsp), %xmm1             # old rr
    movsd %xmm0, 80(%rsp)             # rr = rr_new
    divsd  %xmm1, %xmm0               # beta = rr_new / rr
    movsd  %xmm0, 88(%rsp)

    # ---------- p[i] = r[i] + beta*p[i] ----------
    movq  56(%rsp), %r8               # r
    movq  64(%rsp), %r9               # p
    movq  48(%rsp), %rdi
    xorq  %rsi, %rsi
.Lcg_up2:
    cmpq  %rdi, %rsi
    jge   .Lcg_up2_done
    movsd 88(%rsp), %xmm2             # beta
    mulsd (%r9), %xmm2                # beta * p[i]
    movsd (%r8), %xmm0                # r[i]
    addsd %xmm2, %xmm0                # r[i] + beta*p[i]
    movsd %xmm0, (%r9)
    addq  $8, %r8
    addq  $8, %r9
    incq  %rsi
    jmp   .Lcg_up2
.Lcg_up2_done:
    jmp   .Lcg_iter

.Lcg_done:
    movsd 80(%rsp), %xmm0             # return rr
    addq  $104, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
    .size cg, .-cg


    .section .rodata
    .align 8
.LCsix:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
