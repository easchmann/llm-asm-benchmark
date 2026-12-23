    .text
    .globl cg
    .type cg, @function

    # cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
    # rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rsp+8]=work

cg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Now rsp points to work
    movq    0(%rsp), %r15       # r15 = work (saved)
    # Restore stack frame pointers
    addq    $8, %rsp

    # Save arguments
    movq    %rdi, %r12          # r12 = nx
    movq    %rsi, %r13          # r13 = ny
    movq    %rdx, %r14          # r14 = nz
    movq    %rcx, %rbp          # rbp = iters
    movq    %r8,  %rbx          # rbx = b
    # x pointer: we'll use it directly
    # Actually, let me re-save x properly
    movq    %r9, %r11           # r11 = x

    # Compute total = nx * ny * nz
    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -8(%rsp)      # save total

    # Precompute ny*nz
    movq    %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -16(%rsp)     # save ny*nz

    # Buffers in work:
    # r_buf = work
    # p_buf = work + total * 8
    # q_buf = work + 2 * total * 8
    movq    -8(%rsp), %rax
    shlq    $3, %rax            # rax = total * 8
    leaq    (%r15, %rax), %r10  # r10 = p_buf
    leaq    (%r15, %rax, 2), %r8 # r8 = q_buf

    # ------------------------------------------------------------------
    # Compute A(x) -> q_buf
    # Source: x (r11), Dest: q_buf (r8)
    # ------------------------------------------------------------------
    xorq    %rsi, %rsi          # i = 0
.La_x_i:
    cmpq    %r12, %rsi          # i < nx?
    jge     .La_x_done
    xorq    %rdi, %rdi          # j = 0
.La_x_j:
    cmpq    %r13, %rdi          # j < ny?
    jge     .La_x_i_next
    xorq    %rcx, %rcx          # k = 0
.La_x_k:
    cmpq    %r14, %rcx          # k < nz?
    jge     .La_x_j_next

    # Compute idx = (i*ny + j)*nz + k
    movq    %rsi, %rax
    imulq   %r13, %rax          # i * ny
    addq    %rdi, %rax          # i*ny + j
    imulq   %r14, %rax          # (i*ny+j) * nz
    addq    %rcx, %rax          # idx

    # Load x[idx]
    movq    %rax, %r9
    shlq    $3, %r9             # r9 = idx * 8
    movsd   (%r11, %r9), %xmm0

    # 6 * x[idx]
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1        # xmm1 = 6*x[idx]

    # Subtract neighbors
    # i-1: if i > 0
    testq   %rsi, %rsi
    jz      .Lax_ni
    movq    %rax, %r9
    movq    -16(%rsp), %rax     # ny*nz
    subq    %rax, %r9
    shlq    $3, %r9
    movsd   (%r11, %r9), %xmm2
    subsd   %xmm2, %xmm1
.Lax_ni:

    # i+1: if i < nx-1
    movq    %rsi, %r9
    addq    $1, %r9
    cmpq    %r12, %r9
    jge     .Lax_nip
    movq    %rax, %r9
    movq    -16(%rsp), %rax     # ny*nz
    addq    %rax, %r9
    shlq    $3, %r9
    movsd   (%r11, %r9), %xmm2
    subsd   %xmm2, %xmm1
.Lax_nip:

    # j-1: if j > 0
    testq   %rdi, %rdi
    jz      .Lax_nj
    movq    %rax, %r9
    subq    %r14, %r9           # nz
    shlq    $3, %r9
    movsd   (%r11, %r9), %xmm2
    subsd   %xmm2, %xmm1
.Lax_nj:

    # j+1: if j < ny-1
    movq    %rdi, %r9
    addq    $1, %r9
    cmpq    %r13, %r9
    jge     .Lax_njp
    movq    %rax, %r9
    addq    %r14, %r9           # nz
    shlq    $3, %r9
    movsd   (%r11, %r9), %xmm2
    subsd   %xmm2, %xmm1
.Lax_njp:

    # k-1: if k > 0
    testq   %rcx, %rcx
    jz      .Lax_nk
    movq    %rax, %r9
    subq    $1, %r9
    shlq    $3, %r9
    movsd   (%r11, %r9), %xmm2
    subsd   %xmm2, %xmm1
.Lax_nk:

    # k+1: if k < nz-1
    movq    %rcx, %r9
    addq    $1, %r9
    cmpq    %r14, %r9
    jge     .Lax_nkp
    movq    %rax, %r9
    addq    $1, %r9
    shlq    $3, %r9
    movsd   (%r11, %r9), %xmm2
    subsd   %xmm2, %xmm1
.Lax_nkp:

    # Store to q_buf[idx]
    movq    %rax, %r9
    shlq    $3, %r9
    movsd   %xmm1, (%r8, %r9)

    incq    %rcx
    jmp     .La_x_k
.La_x_j_next:
    incq    %rdi
    jmp     .La_x_j
.La_x_i_next:
    incq    %rsi
    jmp     .La_x_i
.La_x_done:

    # ------------------------------------------------------------------
    # r = b - A(x) => r = b - q_buf, store in r_buf (r15)
    # ------------------------------------------------------------------
    movq    -8(%rsp), %rax      # total
    xorq    %rcx, %rcx
.Lr_loop:
    cmpq    %rax, %rcx
    jge     .Lr_done
    movq    %rcx, %rdx
    shlq    $3, %rdx
    movsd   (%rbx, %rdx), %xmm0
    movsd   (%r8, %rdx), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15, %rdx)
    incq    %rcx
    jmp     .Lr_loop
.Lr_done:

    # ------------------------------------------------------------------
    # p = r (copy work to p_buf)
    # ------------------------------------------------------------------
    movq    -8(%rsp), %rax      # total
    xorq    %rcx, %rcx
.Lp_copy_loop:
    cmpq    %rax, %rcx
    jge     .Lp_copy_done
    movq    %rcx, %rdx
    shlq    $3, %rdx
    movsd   (%r15, %rdx), %xmm0
    movsd   %xmm0, (%r10, %rdx)
    incq    %rcx
    jmp     .Lp_copy_loop
.Lp_copy_done:

    # ------------------------------------------------------------------
    # rr = dot(r, r) = dot(r_buf, r_buf)
    # ------------------------------------------------------------------
    movq    -8(%rsp), %rax      # total
    xorq    %rcx, %rcx
    xorpd   %xmm0, %xmm0        # rr = 0
.Lrr_loop:
    cmpq    %rax, %rcx
    jge     .Lrr_done
    movq    %rcx, %rdx
    shlq    $3, %rdx
    movsd   (%r15, %rdx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lrr_loop
.Lrr_done:
    # xmm0 = rr
    movsd   %xmm0, -24(%rsp)    # save rr

    # ------------------------------------------------------------------
    # Iteration loop
    # ------------------------------------------------------------------
    movq    %rbp, %rcx          # iters
    cmpq    $0, %rcx
    jle     .Literations_done

.Liter:
    # q = A(p) => source = p_buf (r10), dest = q_buf (r8)
    xorq    %rsi, %rsi          # i = 0
.La_p_i:
    cmpq    %r12, %rsi
    jge     .La_p_done
    xorq    %rdi, %rdi          # j = 0
.La_p_j:
    cmpq    %r13, %rdi
    jge     .La_p_i_next
    xorq    %rcx, %rcx          # k = 0
.La_p_k:
    cmpq    %r14, %rcx
    jge     .La_p_j_next

    # idx = (i*ny + j)*nz + k
    movq    %rsi, %rax
    imulq   %r13, %rax
    addq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rcx, %rax

    # Load p_buf[idx]
    movq    %rax, %r9
    shlq    $3, %r9
    movsd   (%r10, %r9), %xmm0

    # 6 * p[idx]
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1

    # i-1
    testq   %rsi, %rsi
    jz      .Lap_ni
    movq    %rax, %r9
    movq    -16(%rsp), %rax
    subq    %rax, %r9
    shlq    $3, %r9
    movsd   (%r10, %r9), %xmm2
    subsd   %xmm2, %xmm1
.Lap_ni:

    # i+1
    movq    %rsi, %r9
    addq    $1, %r9
    cmpq    %r12, %r9
    jge     .Lap_nip
    movq    %rax, %r9
    movq    -16(%rsp), %rax
    addq    %rax, %r9
    shlq    $3, %r9
    movsd   (%r10, %r9), %xmm2
    subsd   %xmm2, %xmm1
.Lap_nip:

    # j-1
    testq   %rdi, %rdi
    jz      .Lap_nj
    movq    %rax, %r9
    subq    %r14, %r9
    shlq    $3, %r9
    movsd   (%r10, %r9), %xmm2
    subsd   %xmm2, %xmm1
.Lap_nj:

    # j+1
    movq    %rdi, %r9
    addq    $1, %r9
    cmpq    %r13, %r9
    jge     .Lap_njp
    movq    %rax, %r9
    addq    %r14, %r9
    shlq    $3, %r9
    movsd   (%r10, %r9), %xmm2
    subsd   %xmm2, %xmm1
.Lap_njp:

    # k-1
    testq   %rcx, %rcx
    jz      .Lap_nk
    movq    %rax, %r9
    subq    $1, %r9
    shlq    $3, %r9
    movsd   (%r10, %r9), %xmm2
    subsd   %xmm2, %xmm1
.Lap_nk:

    # k+1
    movq    %rcx, %r9
    addq    $1, %r9
    cmpq    %r14, %r9
    jge     .Lap_nkp
    movq    %rax, %r9
    addq    $1, %r9
    shlq    $3, %r9
    movsd   (%r10, %r9), %xmm2
    subsd   %xmm2, %xmm1
.Lap_nkp:

    # Store to q_buf[idx]
    movq    %rax, %r9
    shlq    $3, %r9
    movsd   %xmm1, (%r8, %r9)

    incq    %rcx
    jmp     .La_p_k
.La_p_j_next:
    incq    %rdi
    jmp     .La_p_j
.La_p_i_next:
    incq    %rsi
    jmp     .La_p_i
.La_p_done:

    # alpha = rr / dot(p, q)
    # Compute dot(p, q) = dot(r10, r8)
    movq    -8(%rsp), %rax      # total
    xorq    %rcx, %rcx
    xorpd   %xmm1, %xmm1        # pq = 0
.Lpq_loop:
    cmpq    %rax, %rcx
    jge     .Lpq_done
    movq    %rcx, %rdx
    shlq    $3, %rdx
    movsd   (%r10, %rdx), %xmm2
    movsd   (%r8, %rdx), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    incq    %rcx
    jmp     .Lpq_loop
.Lpq_done:
    # xmm1 = pq
    movsd   -24(%rsp), %xmm0    # xmm0 = old rr
    divsd   %xmm1, %xmm0        # xmm0 = alpha = rr / pq
    movsd   %xmm0, -32(%rsp)    # save alpha

    # x = x + alpha * p
    # r = r - alpha * q
    # rr_new = dot(r, r)
    movq    -8(%rsp), %rax      # total
    xorq    %rcx, %rcx
    xorpd   %xmm4, %xmm4        # rr_new = 0
.Liter_update:
    cmpq    %rax, %rcx
    jge     .Liter_update_done
    movq    %rcx, %rdx
    shlq    $3, %rdx

    # x[idx] += alpha * p[idx]
    movsd   (%r10, %rdx), %xmm2    # p[idx]
    movsd   -32(%rsp), %xmm3       # alpha
    mulsd   %xmm2, %xmm3           # alpha * p[idx]
    movsd   (%r11, %rdx), %xmm5    # x[idx]
    addsd   %xmm3, %xmm5
    movsd   %xmm5, (%r11, %rdx)    # store x[idx]

    # r[idx] -= alpha * q[idx]
    movsd   (%r8, %rdx), %xmm2     # q[idx]
    movsd   -32(%rsp), %xmm3       # alpha
    mulsd   %xmm2, %xmm3           # alpha * q[idx]
    movsd   (%r15, %rdx), %xmm5    # r[idx]
    subsd   %xmm3, %xmm5
    movsd   %xmm5, (%r15, %rdx)    # store r[idx]

    # rr_new += r[idx] * r[idx]
    movsd   %xmm5, %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm4

    incq    %rcx
    jmp     .Liter_update
.Liter_update_done:

    # xmm4 = rr_new
    # p = r + (rr_new / old_rr) * p
    movsd   -24(%rsp), %xmm1       # old rr
    divsd   %xmm1, %xmm4           # xmm4 = rr_new / old_rr
    movsd   %xmm4, -40(%rsp)       # save ratio

    movq    -8(%rsp), %rax         # total
    xorq    %rcx, %rcx
.Liter_p_update:
    cmpq    %rax, %rcx
    jge     .Liter_p_update_done
    movq    %rcx, %rdx
    shlq    $3, %rdx

    # p[idx] = r[idx] + ratio * p[idx]
    movsd   (%r15, %rdx), %xmm2    # r[idx]
    movsd   (%r10, %rdx), %xmm3    # p[idx]
    movsd   -40(%rsp), %xmm5       # ratio
    mulsd   %xmm3, %xmm5           # ratio * p[idx]
    addsd   %xmm5, %xmm2           # r[idx] + ratio*p[idx]
    movsd   %xmm2, (%r10, %rdx)    # store p[idx]

    incq    %rcx
    jmp     .Liter_p_update
.Liter_p_update_done:

    # Update rr
    movsd   %xmm4, -24(%rsp)       # rr = rr_new

    decq    %rbp                    # Decrement iters counter
    jg      .Liter

.Literations_done:
    # Return rr in xmm0
    movsd   -24(%rsp), %xmm0

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    retq

    .size cg, .-cg
