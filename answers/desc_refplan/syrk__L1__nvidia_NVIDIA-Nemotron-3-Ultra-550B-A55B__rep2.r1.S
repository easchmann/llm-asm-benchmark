.section .text
.globl syrk
.type syrk, @function
syrk:
    pushq   %rbx                    # save callee-saved rbx
    movq    %rsi, %rbx              # rbx = m
    andq    $-4, %rbx               # rbx = m & -4 (vector loop bound)
    movq    %rdx, %r9               # r9 = C (base), will become current row of C
    movq    %rcx, %r8               # r8 = A (base), will become row i of A
    xorq    %rdx, %rdx              # rdx = i = 0

.Louter:
    # Inner loop over j = 0 .. i
    xorq    %r11, %r11              # r11 = j = 0
    movq    %rcx, %r10              # r10 = row j of A (starts at A)

.Linner:
    # Dot product of row i (r8) and row j (r10) of A, length m
    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator = 0
    vxorpd  %xmm4, %xmm4, %xmm4     # scalar accumulator = 0
    xorq    %rax, %rax              # rax = k = 0

    # Vectorized part: k < rbx, step 4
.Lvec_loop:
    cmpq    %rax, %rbx
    jle     .Lscalar_loop           # if k >= rbx, exit vector loop
    vmovupd (%r8,%rax,8), %ymm3     # load 4 doubles from A[i][k]
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3  # multiply by A[j][k]
    vaddpd  %ymm3, %ymm2, %ymm2     # accumulate
    addq    $4, %rax                # k += 4
    jmp     .Lvec_loop

# Scalar tail: k from rbx to m-1
.Lscalar_loop:
    cmpq    %rax, %rsi
    jle     .Ldot_done              # if k >= m, done
    vmovsd  (%r8,%rax,8), %xmm3     # load A[i][k]
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3  # multiply by A[j][k]
    vaddsd  %xmm3, %xmm4, %xmm4     # accumulate in scalar accumulator (xmm4)
    incq    %rax
    jmp     .Lscalar_loop

.Ldot_done:
    # Horizontal sum of ymm2 (4 lanes) -> scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3   # high 128 bits
    vaddpd  %xmm3, %xmm2, %xmm2     # add high to low
    vhaddpd %xmm2, %xmm2, %xmm2     # horizontal add -> sum in low 64 bits

    # Add scalar tail sum
    vaddsd  %xmm4, %xmm2, %xmm2     # xmm2 = vector_sum + scalar_sum

    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd  (%r9,%r11,8), %xmm3     # load C[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * dot
    vaddsd  %xmm2, %xmm3, %xmm3     # beta*C + alpha*dot
    vmovsd  %xmm3, (%r9,%r11,8)     # store back

    # Next j
    incq    %r11
    leaq    (%r10,%rsi,8), %r10     # r10 += 8*m (next row of A)
    cmpq    %rdx, %r11
    jle     .Linner                 # while j <= i

    # Next i
    incq    %rdx
    leaq    (%r8,%rsi,8), %r8       # r8 += 8*m (next row of A)
    leaq    (%r9,%rdi,8), %r9       # r9 += 8*n (next row of C)
    cmpq    %rdi, %rdx
    jl      .Louter                 # while i < n

    popq    %rbx
    vzeroupper
    ret
.size syrk, .-syrk
