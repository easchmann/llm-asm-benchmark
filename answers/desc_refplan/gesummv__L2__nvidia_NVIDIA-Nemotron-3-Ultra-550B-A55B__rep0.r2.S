.code64
.globl gesummv
.type gesummv, @function
gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    mov     %rdi, %rax                # rax = n
    and     $-4, %rax                 # rax = n & -4 (multiple of 4)
    xor     %r10, %r10                # i = 0

.Louter_loop:
    cmp     %rdi, %r10
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2       # clear A accumulator
    vxorpd  %ymm3, %ymm3, %ymm3       # clear B accumulator

    xor     %r11, %r11                # j = 0

.Linner_vector:
    cmp     %rax, %r11
    jge     .Lreduce_vector

    vmovupd (%r8,%r11,8), %ymm4       # load 4 elements of x
    vmovupd (%rsi,%r11,8), %ymm5      # load 4 elements of A row
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2       # accumulate A

    vmovupd (%rdx,%r11,8), %ymm5      # load 4 elements of B row
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3       # accumulate B

    add     $4, %r11
    jmp     .Linner_vector

.Lreduce_vector:
    # Horizontal reduction of ymm2 (A sum) to xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2       # xmm2[0] = total A vector sum

    # Horizontal reduction of ymm3 (B sum) to xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3       # xmm3[0] = total B vector sum

    # Scalar part for remaining columns
.Lscalar_loop:
    cmp     %rdi, %r11
    jge     .Lstore

    vmovsd  (%r8,%r11,8), %xmm4       # x[j]
    vmovsd  (%rsi,%r11,8), %xmm5      # A[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2       # scalar accumulate A

    vmovsd  (%rdx,%r11,8), %xmm5      # B[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3       # scalar accumulate B

    inc     %r11
    jmp     .Lscalar_loop

.Lstore:
    # tmp[i] = A sum
    vmovsd  %xmm2, (%rcx,%r10,8)

    # y[i] = alpha * A_sum + beta * B_sum
    vmulsd  %xmm2, %xmm0, %xmm4       # alpha * A_sum
    vmulsd  %xmm3, %xmm1, %xmm5       # beta * B_sum
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)

    # Advance to next row
    lea     (%rsi,%rdi,8), %rsi       # A += n*8
    lea     (%rdx,%rdi,8), %rdx       # B += n*8

    inc     %r10
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    ret
.size gesummv, .-gesummv
