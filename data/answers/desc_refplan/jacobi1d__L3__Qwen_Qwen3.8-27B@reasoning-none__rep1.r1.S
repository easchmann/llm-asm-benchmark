    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
.Lconst_3.0:
    .quad 0x4008000000000000  # 3.0
    .quad 0x4008000000000000
    .quad 0x4008000000000000
    .quad 0x4008000000000000

    .text
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # total half-steps = 2 * tsteps
    lea (%rdi, %rdi), %rbx   # rbx = 2 * tsteps

    # Compute vector boundary and scalar boundary
    # We need: vec_end = 1 + ((n-2) & ~3), scalar_end = n - 1
    # Save n in r11
    mov %rsi, %r11

    # vec_end = 1 + ((n-2) & ~3)
    # (n-2) & ~3:
    sub $2, %r11              # r11 = n - 2
    and $-4, %r11             # r11 = (n-2) & ~3
    add $1, %r11              # r11 = 1 + ((n-2) & ~3) = vec_end

    # scalar_end = n - 1, use original n
    # We lost original n, but we can recover: original_n = ? 
    # Actually we need n-1. Let's compute from vec_end? No.
    # Let me save original n differently.

    # Better approach: save original n in a separate register.
    # Let me redo:

    # Actually, let me use r12 for n-1 and r11 for vec_end.
    # But I already overwrote r11. Let me just be careful.

    # Let me restructure: compute both values first.

    # Restart logic:
    # rsi = n (original)
    # We need vec_end and scalar_end = n-1

    # Let me use temporary registers more carefully.
    mov %rsi, %r12            # r12 = n
    sub $1, %r12              # r12 = n - 1 = scalar_end

    # Compute vec_end = 1 + ((n-2) & ~3)
    # Use rsi temporarily
    sub $2, %rsi              # rsi = n - 2
    and $-4, %rsi             # rsi = (n-2) & ~3
    add $1, %rsi              # rsi = vec_end

    # Load 3.0 broadcast into ymm2
    movddup .Lconst_3.0(%rip), %ymm2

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
    vdivsd .Lconst_3.0(%rip), %xmm0 # / 3.0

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
