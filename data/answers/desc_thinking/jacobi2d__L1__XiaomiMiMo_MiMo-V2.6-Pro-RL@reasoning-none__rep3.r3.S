    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rsi, %r15          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B
    movq    %rdi, %r14          # tsteps

    cmpq    $3, %r15
    jl      .Ldone

    leaq    0(,%r15,8), %rbx    # rbx = row stride = 8n

    # ymm15 = 0.2 broadcast to all four doubles
    movq    $0x3FC999999999999A, %rax
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm15

    leaq    -2(%r15), %r10      # r10 = n-2 (interior count per row)

.Ltstep:
    # Phase 1: A -> B
    movq    %r12, %rsi
    movq    %r13, %rdi
    call    .Lcompute

    # Phase 2: B -> A
    movq    %r13, %rsi
    movq    %r12, %rdi
    call    .Lcompute

    decq    %r14
    jnz     .Ltstep

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# ---------------------------------------------------------
# .Lcompute: rsi = src base, rdi = dst base
#   Invariants set by caller and preserved here:
#     rbx  = stride (8n)
#     r10  = n-2
#     ymm15 = 0.2 broadcast
# Computes dst[i][j] = 0.2*(src[i][j] + src[i][j-1] + src[i][j+1]
#                           + src[i-1][j] + src[i+1][j])
# for i = 1..n-2, j = 1..n-2.
# Clobbers: rax, rdx, rdi, rsi, r8, r9, r11, rcx, and
#           all xmm/ymm registers except xmm15/ymm15.
# ---------------------------------------------------------
.Lcompute:
    # Row pointers at i = 1:
    #   r8  = up   = &src[0][0]
    #   r9  = mid  = &src[1][0]
    #   r11 = down = &src[2][0]
    #   rcx = dstrow = &dst[1][0]
    movq    %rsi, %r8
    leaq    (%rsi,%rbx), %r9
    leaq    (%rbx,%rbx), %rax
    leaq    (%rsi,%rax), %r11
    leaq    (%rdi,%rbx), %rcx

    movq    %r10, %rdx          # row counter (n-2 iterations, rows 1..n-2)

.Lrow:
    # Byte offset of column j = 1 is 8
    movq    $8, %rax
    movq    %r10, %rdi          # column counter

    cmpq    $4, %rdi
    jl      .Lcol_scalar

.Lcol_vec:
    # Process 4 interior columns at a time.
    # For outputs at offsets rax .. rax+24 (columns j..j+3):
    #   sum = up[j..j+3] + down[j..j+3]
    #       + mid[j-1..j+2] + mid[j..j+3] + mid[j+1..j+4]
    # Component-wise this is exactly the 5-point stencil.
    vmovupd (%r8,%rax), %ymm1       # up  columns j..j+3
    vmovupd (%r11,%rax), %ymm2      # down columns j..j+3
    vmovupd -8(%r9,%rax), %ymm3     # mid  columns j-1..j+2
    vmovupd (%r9,%rax), %ymm4       # mid  columns j..j+3
    vmovupd 8(%r9,%rax), %ymm5      # mid  columns j+1..j+4

    vaddpd  %ymm1, %ymm2, %ymm0
    vaddpd  %ymm3, %ymm4, %ymm6
    vaddpd  %ymm0, %ymm6, %ymm0
    vaddpd  %ymm0, %ymm5, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax)

    addq    $32, %rax           # advance 4 columns = 32 bytes
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lcol_vec

.Lcol_scalar:
    testq   %rdi, %rdi
    jle     .Lrow_done

.Lcol_s:
    vmovsd  (%r8,%rax), %xmm0           # up[j]
    addsd   (%r11,%rax), %xmm0          # + down[j]
    vmovsd  -8(%r9,%rax), %xmm1         # mid[j-1]
    addsd   (%r9,%rax), %xmm1           # + mid[j]
    addsd   8(%r9,%rax), %xmm1          # + mid[j+1]
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    vmovsd  %xmm0, (%rcx,%rax)

    addq    $8, %rax
    decq    %rdi
    jne     .Lcol_s

.Lrow_done:
    addq    %rbx, %r8           # up   += stride
    addq    %rbx, %r9           # mid  += stride
    addq    %rbx, %r11          # down += stride
    addq    %rbx, %rcx          # dst  += stride

    decq    %rdx
    jnz     .Lrow

    ret

    .section .note.GNU-stack,"",@progbits
