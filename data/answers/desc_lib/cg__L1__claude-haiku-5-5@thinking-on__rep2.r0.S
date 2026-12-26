# x86-64 GNU as, AT&T syntax, System V ABI
# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
#
# Conjugate gradient for A = 6I - (adjacency of the nx*ny*nz grid).
# work layout: r = work[0..N), p = work[N..2N), q = work[2N..3N), N = nx*ny*nz.
# Only SSE2 scalar instructions are used.

    .text
    .globl cg
    .type cg, @function

# Frame slots (byte offsets from %rbp). Frame is 208 bytes below the saved registers.
    .equ NX,    -48
    .equ NY,    -56
    .equ NZ,    -64
    .equ ITERS, -72
    .equ BPTR,  -80
    .equ XPTR,  -88
    .equ RPTR,  -96
    .equ PPTR,  -104
    .equ QPTR,  -112
    .equ NTOT,  -120
    .equ SI,    -128        # ny*nz  (stride in i direction, elements)
    .equ SJ,    -136        # nz     (stride in j direction, elements)
    .equ PHASE, -144        # 0 = initial A(x) pass, 1 = iteration A(p) pass
    .equ ITER,  -152        # remaining iterations
    .equ RR,    -160        # current rr
    .equ RRNEW, -168        # new rr
    .equ ALPHA, -176
    .equ SRCP,  -184        # source vector for the stencil pass

cg:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $208, %rsp

    mov  %rdi, NX(%rbp)
    mov  %rsi, NY(%rbp)
    mov  %rdx, NZ(%rbp)
    mov  %rcx, ITERS(%rbp)
    mov  %r8,  BPTR(%rbp)
    mov  %r9,  XPTR(%rbp)
    mov  16(%rbp), %rax          # 7th argument: work
    mov  %rax, RPTR(%rbp)

    mov  %rdx, SJ(%rbp)          # nz
    mov  %rsi, %rax
    imulq %rdx, %rax             # ny*nz
    mov  %rax, SI(%rbp)
    imulq %rdi, %rax             # nx*ny*nz
    mov  %rax, NTOT(%rbp)

    # P = work + N, Q = work + 2N
    mov  NTOT(%rbp), %rax
    shl  $3, %rax                # N*8 bytes
    mov  RPTR(%rbp), %rdx
    lea  (%rdx,%rax), %rcx
    mov  %rcx, PPTR(%rbp)
    add  %rax, %rcx
    mov  %rcx, QPTR(%rbp)

    # Phase 0: q = A(x)
    mov  XPTR(%rbp), %rax
    mov  %rax, SRCP(%rbp)
    movq $0, PHASE(%rbp)
    jmp  stencil_entry

# ---------------------------------------------------------------
# Reached after q = A(x): r = b - q, p = r, rr = r.r
# ---------------------------------------------------------------
after_init:
    mov  BPTR(%rbp), %rsi
    mov  RPTR(%rbp), %rdi
    mov  PPTR(%rbp), %rdx
    mov  QPTR(%rbp), %rcx
    mov  NTOT(%rbp), %r8
    xor  %rax, %rax
    xorpd %xmm1, %xmm1
init_loop:
    movsd (%rsi,%rax,8), %xmm0   # b
    subsd (%rcx,%rax,8), %xmm0   # b - q
    movsd %xmm0, (%rdi,%rax,8)   # r
    movsd %xmm0, (%rdx,%rax,8)   # p = r
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm1
    inc  %rax
    cmp  %r8, %rax
    jl   init_loop

    movsd %xmm1, RR(%rbp)
    mov  ITERS(%rbp), %rax
    mov  %rax, ITER(%rbp)
    cmpq $0, ITER(%rbp)
    jle  done

# ---------------------------------------------------------------
# Main CG iteration
# ---------------------------------------------------------------
iter_top:
    mov  PPTR(%rbp), %rax
    mov  %rax, SRCP(%rbp)
    movq $1, PHASE(%rbp)
    jmp  stencil_entry

after_iter_stencil:
    # pq = p . q
    mov  PPTR(%rbp), %rsi
    mov  QPTR(%rbp), %rdi
    mov  RPTR(%rbp), %rdx
    mov  XPTR(%rbp), %r8
    mov  NTOT(%rbp), %rcx
    xor  %rax, %rax
    xorpd %xmm1, %xmm1
pq_loop:
    movsd (%rsi,%rax,8), %xmm0
    mulsd (%rdi,%rax,8), %xmm0
    addsd %xmm0, %xmm1
    inc  %rax
    cmp  %rcx, %rax
    jl   pq_loop

    # alpha = rr / pq
    movsd RR(%rbp), %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, ALPHA(%rbp)

    # x += alpha*p ; r -= alpha*q ; rr_new = r.r
    movsd ALPHA(%rbp), %xmm5
    xorpd %xmm3, %xmm3
    xor  %rax, %rax
upd_loop:
    movsd (%rsi,%rax,8), %xmm0   # p
    mulsd %xmm5, %xmm0           # alpha*p
    addsd (%r8,%rax,8), %xmm0    # x + alpha*p
    movsd %xmm0, (%r8,%rax,8)
    movsd (%rdi,%rax,8), %xmm0   # q
    mulsd %xmm5, %xmm0           # alpha*q
    movsd (%rdx,%rax,8), %xmm4   # r
    subsd %xmm0, %xmm4           # r - alpha*q
    movsd %xmm4, (%rdx,%rax,8)
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    inc  %rax
    cmp  %rcx, %rax
    jl   upd_loop
    movsd %xmm3, RRNEW(%rbp)

    # beta = rr_new / rr ; p = r + beta*p
    movsd RRNEW(%rbp), %xmm6
    divsd RR(%rbp), %xmm6
    xor  %rax, %rax
p_loop:
    movsd (%rsi,%rax,8), %xmm0   # p
    mulsd %xmm6, %xmm0           # beta*p
    addsd (%rdx,%rax,8), %xmm0   # + r
    movsd %xmm0, (%rsi,%rax,8)
    inc  %rax
    cmp  %rcx, %rax
    jl   p_loop

    # rr = rr_new
    movsd RRNEW(%rbp), %xmm0
    movsd %xmm0, RR(%rbp)

    decq ITER(%rbp)
    jnz  iter_top

done:
    movsd RR(%rbp), %xmm0
    lea  -40(%rbp), %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

# ---------------------------------------------------------------
# Stencil pass: dst[idx] = A(src)[idx] for all grid points.
#   r12 = src, r13 = dst (q), r14 = idx, r15 = i, rbx = j, r11 = k
#   xmm7 = 6.0
# Afterwards dispatches on PHASE.
# ---------------------------------------------------------------
stencil_entry:
    mov  SRCP(%rbp), %r12
    mov  QPTR(%rbp), %r13
    movabs $0x4018000000000000, %rax   # 6.0
    movq %rax, %xmm7
    xor  %r14, %r14
    xor  %r15, %r15
st_i:
    xor  %rbx, %rbx
st_j:
    xor  %r11, %r11
st_k:
    movsd (%r12,%r14,8), %xmm0
    mulsd %xmm7, %xmm0           # 6*u

    # k-1
    test %r11, %r11
    je   .Lkm1_skip
    subsd -8(%r12,%r14,8), %xmm0
.Lkm1_skip:
    # k+1
    mov  NZ(%rbp), %rax
    dec  %rax
    cmp  %rax, %r11
    jge  .Lkp1_skip
    subsd 8(%r12,%r14,8), %xmm0
.Lkp1_skip:
    # j-1
    test %rbx, %rbx
    je   .Ljm1_skip
    mov  %r14, %rax
    sub  SJ(%rbp), %rax
    subsd (%r12,%rax,8), %xmm0
.Ljm1_skip:
    # j+1
    mov  NY(%rbp), %rax
    dec  %rax
    cmp  %rax, %rbx
    jge  .Ljp1_skip
    mov  %r14, %rax
    add  SJ(%rbp), %rax
    subsd (%r12,%rax,8), %xmm0
.Ljp1_skip:
    # i-1
    test %r15, %r15
    je   .Lim1_skip
    mov  %r14, %rax
    sub  SI(%rbp), %rax
    subsd (%r12,%rax,8), %xmm0
.Lim1_skip:
    # i+1
    mov  NX(%rbp), %rax
    dec  %rax
    cmp  %rax, %r15
    jge  .Lip1_skip
    mov  %r14, %rax
    add  SI(%rbp), %rax
    subsd (%r12,%rax,8), %xmm0
.Lip1_skip:
    movsd %xmm0, (%r13,%r14,8)

    inc  %r14
    inc  %r11
    cmp  NZ(%rbp), %r11
    jl   st_k

    inc  %rbx
    cmp  NY(%rbp), %rbx
    jl   st_j

    inc  %r15
    cmp  NX(%rbp), %r15
    jl   st_i

    cmpq $0, PHASE(%rbp)
    je   after_init
    jmp  after_iter_stencil

    .size cg, .-cg

    .section .note.GNU-stack,"",@progbits
