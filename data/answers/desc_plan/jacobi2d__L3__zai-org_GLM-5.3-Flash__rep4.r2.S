# jacobi2d(tsteps, n, A, B)
# System V AMD64, GNU assembler, AT&T syntax.
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Repeat tsteps times:
#   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])  (interior)
#   then the same from B back into A.
# Borders unchanged. 128-bit xmm math (AVX encoding), unaligned moves only.
#
# Fix vs. previous version: the 0.2 constant must be present in BOTH lanes of
# its xmm register (vmovsd only fills lane 0 and zeroes lane 1, which wrongly
# zeroed the second double of every vector pair).  Use vmovddup to broadcast.

    .text
    .globl jacobi2d
    .type  jacobi2d, @function

    .section .rodata
    .align 8
.LC02:
    .double 0.2

    .text
jacobi2d:
    # no function calls are made, but we use callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r15

    mov %rsi, %rbx          # rbx = rowBytes = 8*n
    shl $3, %rbx
    sub $2, %rsi
    mov %rsi, %r15          # r15 = m = n-2 (interior elements per row/rows)

    vmovddup .LC02(%rip), %xmm5   # xmm5 = (0.2, 0.2) in both lanes

.Louter:
    # sweep 1: src = A (rdx), dst = B (rcx).  "Gosub" into the shared kernel:
    # the kernel is entered by an unconditional jump after pushing a return
    # label, and it returns with the `ret` at the end of the kernel body.
    # The kernel never touches the stack, so this is safe.
    lea .Lret1(%rip), %rax
    push %rax
    jmp .Lkernel
.Lret1:
    xchg %rdx, %rcx         # sweep 2: src = B, dst = A
    lea .Lret2(%rip), %rax
    push %rax
    jmp .Lkernel
.Lret2:
    xchg %rdx, %rcx         # restore A in rdx, B in rcx
    dec %rdi
    jnz .Louter

    pop %r15
    pop %r13
    pop %r12
    pop %rbx
    ret

# ---------------------------------------------------------------------------
# Shared stencil kernel.  Entry state:
#   rdx = src base pointer, rcx = dst base pointer
#   rbx = rowBytes, r15 = m, xmm5 = (0.2, 0.2), rdi = outer counter (preserved)
# Clobbers: rax, r8..r13, rsi, xmm0..xmm4.  Preserves rdx, rcx, rbx, r15, rdi.
# ---------------------------------------------------------------------------
.Lkernel:
    mov %r15, %r9
    and $1, %r9             # r9 = tail flag (m odd -> 1)

    mov %rdx, %r10
    add %rbx, %r10          # r10 = srcRow   (row i = 1)
    mov %rdx, %r11          # r11 = srcUp    (row i-1 = 0)
    lea (%rdx,%rbx,2), %r12 # r12 = srcDown  (row i+1 = 2)
    mov %rcx, %r13
    add %rbx, %r13          # r13 = dstRow   (row i = 1)
    mov %r15, %rsi          # rsi = row counter = m rows

.Lrow:
    mov $8, %rax            # rax = byte column offset (j = 1)
    mov %r15, %r8
    shr $1, %r8             # r8 = vcnt = floor(m/2) vector iterations

.Lvec:
    test %r8, %r8
    jz .Lvecend
    # For a pair of columns (j, j+1):
    #   xmm0 = (c[j-1], c[j])   == left-neighbour pair
    #   xmm1 = (c[j],   c[j+1]) == center pair
    #   xmm2 = (c[j+1], c[j+2]) == right-neighbour pair
    #   xmm3 = up pair at (j, j+1)
    #   xmm4 = down pair at (j, j+1)
    # Lane-wise: lane0 = c[j-1]+c[j+1]+c[j]+up+down, lane1 = c[j]+c[j+2]+c[j+1]+...
    vmovupd -8(%r10,%rax), %xmm0
    vmovupd (%r10,%rax), %xmm1
    vmovupd 8(%r10,%rax), %xmm2
    vmovupd (%r11,%rax), %xmm3
    vmovupd (%r12,%rax), %xmm4
    vaddpd %xmm2, %xmm0, %xmm0      # left + right
    vaddpd %xmm4, %xmm3, %xmm3      # up + down
    vaddpd %xmm0, %xmm1, %xmm1      # + center
    vaddpd %xmm3, %xmm1, %xmm1
    vmulpd %xmm5, %xmm1, %xmm1      # * 0.2 (both lanes)
    vmovupd %xmm1, (%r13,%rax)
    add $16, %rax
    dec %r8
    jmp .Lvec
.Lvecend:

    # Scalar tail: one leftover column (j = n-2) when m is odd.
    test %r9, %r9
    jz .Lnotail
    mov %rbx, %rax          # 8*n
    sub $16, %rax           # offset of column n-2: 8*(n-2)
    vmovsd -8(%r10,%rax), %xmm0     # left
    vmovsd 8(%r10,%rax), %xmm1      # right
    vmovsd (%r11,%rax), %xmm2       # up
    vmovsd (%r12,%rax), %xmm3       # down
    vmovsd (%r10,%rax), %xmm4       # center
    vaddsd %xmm1, %xmm0, %xmm0      # left + right
    vaddsd %xmm3, %xmm2, %xmm2      # up + down
    vaddsd %xmm2, %xmm4, %xmm4      # + center
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm5, %xmm0, %xmm0      # * 0.2 (lane 0 of xmm5 is 0.2)
    vmovsd %xmm0, (%r13,%rax)
.Lnotail:

    add %rbx, %r10
    add %rbx, %r11
    add %rbx, %r12
    add %rbx, %r13
    dec %rsi
    jnz .Lrow

    ret                     # returns to the pushed label in .Louter
    .size jacobi2d, .-jacobi2d
