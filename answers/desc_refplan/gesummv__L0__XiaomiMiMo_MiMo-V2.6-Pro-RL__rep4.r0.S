    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Arguments (System V):
    #   rdi = n, xmm0 = alpha, xmm1 = beta
    #   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    #
    # rdi becomes 8*n (byte size of a row / rest of a column)
    # rax becomes 8*(n & -4)  =  byte length of the vectorized part of a row
    # r10 = 8*i  (row counter), r11 = byte offset j*8 within current row
    # rsi, rdx walk over the current rows of A and B
    # rcx, r9 walk over tmp and y

    shl     $3, %rdi                # rdi = 8*n
    mov     %rdi, %rax
    and     $-32, %rax              # rax = 8*(n & ~3)
    xor     %r10d, %r10d            # i = 0 (in bytes)

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # sum of A[i][j]*x[j]
    vxorpd  %ymm3, %ymm3, %ymm3     # sum of B[i][j]*x[j]
    xor     %r11d, %r11d            # j = 0 (in bytes)

.Lvec:
    cmp     %rax, %r11
    jae     .Lreduce

    vmovupd (%rsi,%r11), %ymm4      # A[i][j..j+3]
    vmovupd (%r8,%r11),  %ymm5      # x[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2     # tmp[i] partial

    vmovupd (%rdx,%r11), %ymm4      # B[i][j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3     # y[i] partial

    add     $32, %r11
    jmp     .Lvec

.Lreduce:
    # reduce ymm2/ymm3 to scalar sums in the low lanes of xmm2/xmm3
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     # sum in both lanes
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

.Lscal:
    cmp     %rdi, %r11
    jae     .Lrowend

    vmovsd  (%rsi,%r11), %xmm4
    vmulsd  (%r8,%r11),  %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vmovsd  (%rdx,%r11), %xmm5
    vmulsd  (%r8,%r11),  %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    add     $8, %r11
    jmp     .Lscal

.Lrowend:
    vmovsd  %xmm2, (%rcx)           # tmp[i] = A row sum
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta  * B row sum
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)            # y[i]

    add     $8, %rcx                # next tmp element
    add     $8, %r9                 # next y element
    add     %rdi, %rsi              # next row of A
    add     %rdi, %rdx              # next row of B
    add     $8, %r10                # i++
    cmp     %rdi, %r10
    jb      .Lrow

    vzeroupper
    ret
    .size gesummv, .-gesummv
