    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
.Lconst_3.0:
    .quad 0x4008000000000000  # 3.0

    .text
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # total half-steps = 2 * tsteps
    lea (%rdi, %rdi), %rbx   # rbx = 2 * tsteps

    # r12 = n - 1 (scalar end)
    mov %rsi, %r12
    sub $1, %r12

    # rsi = vec_end = 1 + ((n-2) & ~3)
    # We need original n for this; rsi still holds n
    sub $2, %rsi
    and $-4, %rsi
    add $1, %rsi

    # Load 3.0 into a scalar and broadcast to all lanes
    movsd .Lconst_3.0(%rip), %xmm2
    movhlps %xmm2, %xmm2   # duplicate upper to lower, now xmm2 = [3.0, 3.0]
    movdqa %xmm2, %ymm2     # broadcast to 256 bits: all four lanes = 3.0

half_step_loop:
    test %rbx, %rbx
    je done

    # Vector part: i from 1 while i < rsi, step 4
    mov $1, %rax
vec_loop:
    cmp %rsi, %rax
    jge vec_done

    # Compute 8*i in r10
    mov %rax, %r10
    sal $3, %r10              # r10 = 8*i

    # Load src[i-1 .. i+2] from rdx + 8*i - 8
    lea -8(%r10), %r11
    vmovupd (%rdx, %r11), %ymm0

    # Load src[i .. i+3] from rdx + 8*i
    vmovupd (%rdx, %r10), %ymm1

    # Load src[i+1 .. i+4] from rdx + 8*i + 8
    lea 8(%r10), %r11
    vmovupd (%rdx, %r11), %ymm3

    # ymm0 = ymm0 + ymm1 + ymm3
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0

    # Store to dst + 8*i
    vmovupd %ymm0, (%rcx, %r10)

    add $4, %rax
    jmp vec_loop

vec_done:
    # Scalar part: i from rax while i < r12
scalar_loop:
    cmp %r12, %rax
    jge scalar_done

    # Compute 8*i
    mov %rax, %r10
    sal $3, %r10              # r10 = 8*i

    # Load and compute
    vmovsd (%rdx, %r10), %xmm0      # src[i]
    vmovsd -8(%rdx, %r10), %xmm1    # src[i-1]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%rdx, %r10), %xmm1     # src[i+1]
    vaddsd %xmm1, %xmm0, %xmm0
    vdivsd .Lconst_3.0(%rip), %xmm0, %xmm0 # / 3.0

    # Store
    vmovsd %xmm0, (%rcx, %r10)

    add $1, %rax
    jmp scalar_loop

scalar_done:
    # Swap src and dst
    xchg %rdx, %rcx

    dec %rbx
    jmp half_step_loop

done:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
