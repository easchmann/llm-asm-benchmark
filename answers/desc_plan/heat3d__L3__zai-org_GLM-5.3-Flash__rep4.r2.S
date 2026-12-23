# heat3d - 3D 7-point heat stencil, SSE2/AVX (no AVX-512), GNU as, AT&T syntax
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Element (i,j,k) of an n x n x n array is at index (i*n + j)*n + k.
# Per time iteration: B = A + 0.125 * laplacian3d(A), then A = same from B.
# Implemented as 2*tsteps half-steps S -> D with the source/dest swapped
# each half-step; only interior points 1 <= i,j,k <= n-2 are written.

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    # Guard (defensive only; contract guarantees n >= 3, tsteps >= 1)
    # NOTE: jumps to a bare ret BEFORE any callee-saved registers are pushed.
    cmpq $3, %rsi
    jl .Lret
    cmpq $1, %rdi
    jl .Lret

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp

    # Stack frame:
    #   (%rsp)   : half-step counter (= 2*tsteps)
    #   8(%rsp)  : ioff = i * strideI (byte offset of current i-plane)
    leaq (%rdi,%rdi), %rax      # one time step = two half-steps (A->B, B->A)
    movq %rax, (%rsp)

    movq %rdx, %r12             # r12 = S = source array (starts as A)
    movq %rcx, %r13             # r13 = D = destination array (starts as B)

    movq %rsi, %rbx
    subq $2, %rbx               # rbx = m = n-2 (interior count per axis)
    movq %rsi, %rbp
    shlq $3, %rbp               # rbp = strideJ = 8n bytes
    movq %rsi, %r10
    imulq %rsi, %r10
    shlq $3, %r10               # r10 = strideI = 8*n*n bytes
    movq %rsi, %r11
    addq $-5, %r11              # r11 = vecLimit = n-5 = m-3 (last k for a full 4-lane vector)

    # ymm5 = 0.125 in all lanes.
    # FIX: 0.125 = 2^-3 -> IEEE double exponent field 1023-3 = 1020 = 0x3FC,
    # i.e. 0x3FC0000000000000. The previous version used 0x3FB0000000000000,
    # which is 0.0625, so every interior element was computed with the wrong
    # coefficient.
    vbroadcastsd .Lc125(%rip), %ymm5

.Ltime:
    # ioff must be reset to strideI at the start of EVERY half-step;
    # it keeps growing inside the i loop, so reusing it across half-steps
    # would point the line pointers outside the arrays.
    movq %r10, 8(%rsp)          # ioff = strideI (i = 1)

    movq %rbx, %r14             # i counter: m down to 1
.Li:
    # Derive the six source line pointers (plus destination line) for j = 1
    movq %r12, %r8
    addq 8(%rsp), %r8           # r8  = L(i, 0)   = S + ioff
    leaq (%r8,%rbp,2), %r9      # r9  = L(i, 2)   (j+1 for j = 1)
    movq %r8, %rsi
    subq %r10, %rsi
    addq %rbp, %rsi             # rsi = L(i-1, 1)
    leaq (%r8,%r10), %rdx
    addq %rbp, %rdx             # rdx = L(i+1, 1)
    leaq (%r8,%rbp), %rdi       # rdi = L(i, 1)   (center line)
    leaq (%r13,%rbp), %rcx
    addq 8(%rsp), %rcx          # rcx = Ld(i, 1)  = D + ioff + strideJ

    movq %rbx, %r15             # j counter: m down to 1
.Lj:
    movl $1, %eax               # rax = k (element units), starting at 1

.Lv:                            # ---- phase V: AVX, 4 doubles per iteration ----
    cmpq %r11, %rax
    jg .Ltail                   # rax > m-3 -> no full vector fits, go to tail
    vmovupd (%rdi,%rax,8), %ymm1         # center c
    vmovupd -8(%rdi,%rax,8), %ymm2       # k-1 neighbor
    vsubpd %ymm1, %ymm2, %ymm0
    vmovupd 8(%rdi,%rax,8), %ymm2        # k+1 neighbor
    vsubpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    vmovupd (%r8,%rax,8), %ymm2          # j-1 neighbor
    vsubpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    vmovupd (%r9,%rax,8), %ymm2          # j+1 neighbor
    vsubpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    vmovupd (%rsi,%rax,8), %ymm2         # i-1 neighbor
    vsubpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    vmovupd (%rdx,%rax,8), %ymm2         # i+1 neighbor
    vsubpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0           # * 0.125
    vaddpd %ymm1, %ymm0, %ymm0           # + center
    vmovupd %ymm0, (%rcx,%rax,8)
    addq $4, %rax
    jmp .Lv

.Ltail:                         # ---- phase T: scalar SSE2 tail (0..3 points) ----
    cmpq %rbx, %rax
    jg .Ljnext                  # rax > m -> line done
    movsd (%rdi,%rax,8), %xmm1           # center
    movsd -8(%rdi,%rax,8), %xmm2         # k-1 neighbor
    subsd %xmm1, %xmm2
    movaps %xmm2, %xmm0
    movsd 8(%rdi,%rax,8), %xmm2          # k+1 neighbor
    subsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd (%r8,%rax,8), %xmm2            # j-1 neighbor
    subsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd (%r9,%rax,8), %xmm2            # j+1 neighbor
    subsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd (%rsi,%rax,8), %xmm2           # i-1 neighbor
    subsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd (%rdx,%rax,8), %xmm2           # i+1 neighbor
    subsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    mulsd %xmm5, %xmm0                   # * 0.125
    addsd %xmm1, %xmm0                   # + center
    movsd %xmm0, (%rcx,%rax,8)
    incq %rax
    jmp .Ltail

.Ljnext:
    addq %rbp, %rdi             # advance all six line pointers by strideJ
    addq %rbp, %rsi
    addq %rbp, %rdx
    addq %rbp, %rcx
    addq %rbp, %r8
    addq %rbp, %r9
    decq %r15
    jnz .Lj

    addq %r10, 8(%rsp)          # ioff += strideI (next i-plane)
    decq %r14
    jnz .Li

    # Swap source/destination for the next half-step
    movq %r12, %rax
    movq %r13, %r12
    movq %rax, %r13
    decq (%rsp)                 # one half-step done (out of 2*tsteps)
    jnz .Ltime

    vzeroupper
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.Lret:
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 32
.Lc125:
    .quad 0x3fc0000000000000    # 0.125 (2^-3, exponent field 0x3FC)
