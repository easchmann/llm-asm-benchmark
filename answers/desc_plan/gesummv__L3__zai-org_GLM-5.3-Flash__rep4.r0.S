# gesummv: y = alpha*A*x + beta*B*x  (A, B: n x n row-major; x, y, tmp: n)
#
# System V args:  rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
#                 rcx = tmp (unused), r8 = x, r9 = y
#
# Note: since there are only 6 integer/pointer arguments and 6 GP argument
# registers, all of them (including y) arrive in registers; nothing is on
# the stack.

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    push %rbx                       # keep rsp 16-byte aligned

    # register setup
    mov  %r8, %rbx                  # rbx = base of x (callee-saved)
    mov  %rdi, %rax
    shl  $3, %rax                   # rax = row stride in bytes = 8*n
    mov  %rax, %rcx                 # rcx = stride; also scalar-tail byte limit
    mov  %rax, %r8
    andq $-32, %r8                  # r8 = vector-loop byte limit (multiple of 32)
    # rdi = outer row counter (n), rsi = A, rdx = B, r9 = y write pointer

.Louter:
    # zero per-row accumulators
    vxorpd %ymm2, %ymm2, %ymm2      # A-row accumulator
    vxorpd %ymm3, %ymm3, %ymm3      # B-row accumulator
    xor   %r10d, %r10d              # r10 = byte offset within current row

    # ---- vector loop: j = 0 .. (n & ~3)-1, 4 doubles per iteration ----
.Lvloop:
    cmp  %r10, %r8
    jbe  .Ltail
    vmovupd (%rsi,%r10), %ymm6      # A(i, j..j+3)
    vmovupd (%rbx,%r10), %ymm7      # x(j..j+3)
    vmulpd %ymm7, %ymm6, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2
    vmovupd (%rdx,%r10), %ymm6      # B(i, j..j+3)
    vmulpd %ymm7, %ymm6, %ymm6
    vaddpd %ymm6, %ymm3, %ymm3
    add  $32, %r10
    jmp  .Lvloop

    # ---- scalar tail: remaining 1..3 elements (or all n when n < 4) ----
.Ltail:
    vxorpd %xmm4, %xmm4, %xmm4      # scalar accumulator for A row
    vxorpd %xmm5, %xmm5, %xmm5      # scalar accumulator for B row
.Lsloop:
    cmp  %r10, %rcx
    jbe  .Lreduce
    vmovsd (%rsi,%r10), %xmm6
    vmulsd (%rbx,%r10), %xmm6, %xmm6    # A(i,j) * x(j)
    vmovsd (%rdx,%r10), %xmm7
    vmulsd (%rbx,%r10), %xmm7, %xmm7    # B(i,j) * x(j)
    vaddsd %xmm6, %xmm4, %xmm4
    vaddsd %xmm7, %xmm5, %xmm5
    add  $8, %r10
    jmp  .Lsloop

    # ---- horizontal reduction of the vector accumulators ----
.Lreduce:
    vextractf128 $1, %ymm2, %xmm6       # a2, a3
    vaddpd  %xmm2, %xmm6, %xmm6         # lane0 = a0+a2, lane1 = a1+a3
    vhaddpd %xmm6, %xmm6, %xmm6         # dotA in both lanes
    vextractf128 $1, %ymm3, %xmm7       # b2, b3
    vaddpd  %xmm3, %xmm7, %xmm7         # lane0 = b0+b2, lane1 = b1+b3
    vhaddpd %xmm7, %xmm7, %xmm7         # dotB in both lanes
    vaddsd  %xmm4, %xmm6, %xmm6         # add scalar tail contributions (A)
    vaddsd  %xmm5, %xmm7, %xmm7         # add scalar tail contributions (B)

    # ---- scale and store y[i] = alpha*dotA + beta*dotB ----
    vmulsd %xmm0, %xmm6, %xmm6          # alpha * dotA
    vmulsd %xmm1, %xmm7, %xmm7          # beta  * dotB
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%r9)
    add  $8, %r9                        # advance y pointer

    # ---- advance row bases, next row ----
    add  %rcx, %rsi                     # A row base += 8*n
    add  %rcx, %rdx                     # B row base += 8*n
    dec  %rdi
    jnz  .Louter

    vzeroupper
    pop  %rbx
    ret
    .size gesummv, .-gesummv
