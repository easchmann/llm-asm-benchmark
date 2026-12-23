    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
.Lconst_3.0:
    .dword 0x3FE3333333333333  # 1.0
    .dword 0x3FE3333333333333
    .dword 0x3FE3333333333333
    .dword 0x3FE3333333333333

    .text
jacobi1d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # We need to do 2 * tsteps half-steps
    shl $1, %rdi
    mov %rdi, %rbx          # rbx = total half-steps remaining

    # Compute vector limit: r8 = 1 + ((n - 2) & -4)
    # n is in rsi
    lea (%rsi, -2), %r8     # r8 = n - 2
    and $-4, %r8             # r8 = (n-2) & -4
    add $1, %r8              # r8 = 1 + ((n-2) & -4)

    # r9 = n - 1 (end of interior, exclusive bound for scalar loop)
    lea (%rsi, -1), %r9

    # Load 3.0 broadcast into ymm2
    movaps .Lconst_3.0(%rip), %ymm2

half_step_loop:
    test %rbx, %rbx
    je done

    # Vector part: i from 1 while i < r8, step 4
    mov $1, %rax
vec_loop:
    cmp %r8, %rax
    jge vec_done

    # src = rdx, dst = rcx
    # i = rax
    # Load src[i-1..i+2]: address = rdx + 8*i - 8
    movq %rax, %r10
    sal $3, %r10            # r10 = 8*i
    sub $8, %r10            # r10 = 8*i - 8
    vmovupd (%rdx, %r10), %ymm0
    # src[i..i+3]: address = rdx + 8*i
    vmovupd (%rdx, %rax, 3), %ymm1    # rdx + 8*i
    # src[i+1..i+4]: address = rdx + 8*i + 8
    vmovupd 8(%rdx, %rax, 3), %ymm3   # rdx + 8*i + 8

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0

    # Store to dst + 8*i
    vmovupd %ymm0, (%rcx, %rax, 3)

    add $4, %rax
    jmp vec_loop

vec_done:
    # Scalar part: i while i < r9
    # rax currently holds the first i >= r8, which is the first scalar index
    # But rax might have gone past r9 if vector part covered everything
    # Actually rax was last added by 4, so it could be at r8 or beyond
    # We need to start scalar from max(rax, 1) but rax is already >= r8 >= 1
    # Actually after the vec loop, rax >= r8. The scalar loop goes from rax to r9-1

scalar_loop:
    cmp %r9, %rax
    jge scalar_done

    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    movq %rax, %r10
    sal $3, %r10            # r10 = 8*i

    movsd (%rdx, %r10), %xmm0      # src[i]
    addsd -8(%rdx, %r10), %xmm0    # + src[i-1]
    addsd 8(%rdx, %r10), %xmm0     # + src[i+1]
    divsd .Lconst_3.0(%rip), %xmm0  # / 3.0

    movsd %xmm0, (%rcx, %r10)      # dst[i]

    add $1, %rax
    jmp scalar_loop

scalar_done:
    # Swap rdx and rcx
    xchg %rdx, %rcx

    dec %rbx
    jmp half_step_loop

done:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
