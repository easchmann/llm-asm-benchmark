    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
.Lconst_3.0:
    .quad 0x4008000000000000  # 3.0

    .text
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # We will use:
    # r8  = remaining half-steps (2 * tsteps)
    # r9  = n - 1 (scalar loop end / last interior index)
    # r10 = vec_end (exclusive bound for vector loop, i.e., max i + 1)
    # rax = current index i
    # rdx = source pointer
    # rcx = destination pointer
    # ymm2 = broadcast of 3.0

    # Calculate 2 * tsteps into r8
    mov %rdi, %r8
    sal $1, %r8            # r8 = 2 * tsteps

    # Calculate n - 1 into r9
    mov %rsi, %r9
    dec %r9                # r9 = n - 1

    # Calculate vec_end = 1 + ((n-2) & -4)
    # Let m = n - 2. If m < 1, vec_end should be 1 (no vector ops).
    # If m >= 1, vec_end = 1 + (m & -4).
    # Note: (m & -4) is floor(m/4)*4.
    # Example: n=5, m=3, m&-4=0, vec_end=1. Loop i from 1 to <1? No, 1 < 1 is false. Correct.
    # Example: n=6, m=4, m&-4=4, vec_end=5. Loop i from 1 to <5? i=1. 1+3=4 < 6? Yes. Correct.
    # Example: n=7, m=5, m&-4=4, vec_end=5. Loop i from 1 to <5? i=1. 1+3=4 < 7? Yes. Correct.
    # Example: n=9, m=7, m&-4=4, vec_end=5. Loop i from 1 to <5? i=1. 1+3=4 < 9? Yes. Correct.
    
    mov %rsi, %r10
    sub $2, %r10
    and $-4, %r10
    add $1, %r10           # r10 = vec_end

    # Load 3.0 into ymm2
    vbroadcastsd .Lconst_3.0(%rip), %ymm2

half_step_loop:
    test %r8, %r8
    je done

    # Vector part: i from 1 while i < r10, step 4
    mov $1, %rax
vec_loop:
    cmp %r10, %rax
    jge vec_done

    # Compute 8*i in r11
    mov %rax, %r11
    sal $3, %r11           # r11 = 8*i

    # Load src[i-1 .. i+2], src[i .. i+3], src[i+1 .. i+4]
    # Addresses:
    # src + 8*i - 8  -> -8(%rdx, %r11)
    # src + 8*i      ->  (%rdx, %r11)
    # src + 8*i + 8  -> 8(%rdx, %r11)
    
    vmovupd -8(%rdx, %r11), %ymm0
    vmovupd (%rdx, %r11), %ymm1
    vmovupd 8(%rdx, %r11), %ymm3

    # ymm0 = ymm0 + ymm1 + ymm3
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    
    # ymm0 = ymm0 / 3.0
    vdivpd %ymm2, %ymm0, %ymm0

    # Store to dst + 8*i
    vmovupd %ymm0, (%rcx, %r11)

    add $4, %rax
    jmp vec_loop

vec_done:
    # Scalar part: i from rax while i < r9
scalar_loop:
    cmp %r9, %rax
    jge scalar_done

    # Compute 8*i in r11
    mov %rax, %r11
    sal $3, %r11           # r11 = 8*i

    # Load and compute
    vmovsd -8(%rdx, %r11), %xmm0   # src[i-1]
    vmovsd (%rdx, %r11), %xmm1     # src[i]
    vaddsd %xmm1, %xmm0, %xmm0     # src[i-1] + src[i]
    vmovsd 8(%rdx, %r11), %xmm1    # src[i+1]
    vaddsd %xmm1, %xmm0, %xmm0     # src[i-1] + src[i] + src[i+1]
    vdivsd .Lconst_3.0(%rip), %xmm0, %xmm0 # / 3.0

    # Store
    vmovsd %xmm0, (%rcx, %r11)

    add $1, %rax
    jmp scalar_loop

scalar_done:
    # Swap src and dst
    xchg %rdx, %rcx

    dec %r8
    jmp half_step_loop

done:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
