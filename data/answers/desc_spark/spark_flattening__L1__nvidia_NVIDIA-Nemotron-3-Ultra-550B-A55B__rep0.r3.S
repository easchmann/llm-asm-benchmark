.section .rodata
.align 32
# Vector constants (4 doubles each)
.constants:
    .double 1e-99, 1e-99, 1e-99, 1e-99   # 1e-99
    .double 0.85, 0.85, 0.85, 0.85       # 0.85
    .double 0.75, 0.75, 0.75, 0.75       # 0.75
    .double 0.1, 0.1, 0.1, 0.1           # 0.1
    .double 0.5, 0.5, 0.5, 0.5           # 0.5
    .double 1.0, 1.0, 1.0, 1.0           # 1.0
.abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
.zero_vec:
    .quad 0, 0, 0, 0

.section .text
.align 16
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $512, %rsp            # stack space for local arrays (480 bytes) + alignment

    mov     %rdi, %rbx            # n
    mov     %rsi, %r12            # q
    mov     %rdx, %r13            # flat
    xor     %r14, %r14            # i = 0

    # Load vector constants into ymm10-ymm15
    vmovapd .constants(%rip), %ymm10      # 1e-99
    vmovapd .constants+32(%rip), %ymm11   # 0.85
    vmovapd .constants+64(%rip), %ymm12   # 0.75
    vmovapd .constants+96(%rip), %ymm13   # 0.1
    vmovapd .constants+128(%rip), %ymm14  # 0.5
    vmovapd .constants+160(%rip), %ymm15  # 1.0

.loop_vec:
    cmp     %r14, %rbx
    jge     .scalar_loop          # i >= n
    lea     4(%r14), %rax
    cmp     %rax, %rbx
    jl      .scalar_loop          # less than 4 elements left

    # ---- Vectorized loop for 4 cells ----
    # r15 = q + 56*i
    mov     %r14, %rax
    imul    $56, %rax, %r15
    add     %r12, %r15

    # Load 7 pressures (k = -3..3) into stack [rsp + 0 .. 223]
    # Pressure offset = 56*k + 200
    # k=-3: 32
    vmovsd  32(%r15), %xmm0; vmovsd %xmm0, 0(%rsp)
    vmovsd  88(%r15), %xmm0; vmovsd %xmm0, 8(%rsp)
    vmovsd 144(%r15), %xmm0; vmovsd %xmm0, 16(%rsp)
    vmovsd 200(%r15), %xmm0; vmovsd %xmm0, 24(%rsp)
    # k=-2: 88
    vmovsd  88(%r15), %xmm0; vmovsd %xmm0, 32(%rsp)
    vmovsd 144(%r15), %xmm0; vmovsd %xmm0, 40(%rsp)
    vmovsd 200(%r15), %xmm0; vmovsd %xmm0, 48(%rsp)
    vmovsd 256(%r15), %xmm0; vmovsd %xmm0, 56(%rsp)
    # k=-1: 144
    vmovsd 144(%r15), %xmm0; vmovsd %xmm0, 64(%rsp)
    vmovsd 200(%r15), %xmm0; vmovsd %xmm0, 72(%rsp)
    vmovsd 256(%r15), %xmm0; vmovsd %xmm0, 80(%rsp)
    vmovsd 312(%r15), %xmm0; vmovsd %xmm0, 88(%rsp)
    # k=0: 200
    vmovsd 200(%r15), %xmm0; vmovsd %xmm0, 96(%rsp)
    vmovsd 256(%r15), %xmm0; vmovsd %xmm0, 104(%rsp)
    vmovsd 312(%r15), %xmm0; vmovsd %xmm0, 112(%rsp)
    vmovsd 368(%r15), %xmm0; vmovsd %xmm0, 120(%rsp)
    # k=1: 256
    vmovsd 256(%r15), %xmm0; vmovsd %xmm0, 128(%rsp)
    vmovsd 312(%r15), %xmm0; vmovsd %xmm0, 136(%rsp)
    vmovsd 368(%r15), %xmm0; vmovsd %xmm0, 144(%rsp)
    vmovsd 424(%r15), %xmm0; vmovsd %xmm0, 152(%rsp)
    # k=2: 312
    vmovsd 312(%r15), %xmm0; vmovsd %xmm0, 160(%rsp)
    vmovsd 368(%r15), %xmm0; vmovsd %xmm0, 168(%rsp)
    vmovsd 424(%r15), %xmm0; vmovsd %xmm0, 176(%rsp)
    vmovsd 480(%r15), %xmm0; vmovsd %xmm0, 184(%rsp)
    # k=3: 368
    vmovsd 368(%r15), %xmm0; vmovsd %xmm0, 192(%rsp)
    vmovsd 424(%r15), %xmm0; vmovsd %xmm0, 200(%rsp)
    vmovsd 480(%r15), %xmm0; vmovsd %xmm0, 208(%rsp)
    vmovsd 536(%r15), %xmm0; vmovsd %xmm0, 216(%rsp)

    # Load 5 velocities (k = -2..2) into stack [rsp + 224 .. 383]
    # Velocity offset = 56*k + 176
    # k=-2: 64
    vmovsd  64(%r15), %xmm0; vmovsd %xmm0, 224(%rsp)
    vmovsd 120(%r15), %xmm0; vmovsd %xmm0, 232(%rsp)
    vmovsd 176(%r15), %xmm0; vmovsd %xmm0, 240(%rsp)
    vmovsd 232(%r15), %xmm0; vmovsd %xmm0, 248(%rsp)
    # k=-1: 120
    vmovsd 120(%r15), %xmm0; vmovsd %xmm0, 256(%rsp)
    vmovsd 176(%r15), %xmm0; vmovsd %xmm0, 264(%rsp)
    vmovsd 232(%r15), %xmm0; vmovsd %xmm0, 272(%rsp)
    vmovsd 288(%r15), %xmm0; vmovsd %xmm0, 280(%rsp)
    # k=0: 176
    vmovsd 176(%r15), %xmm0; vmovsd %xmm0, 288(%rsp)
    vmovsd 232(%r15), %xmm0; vmovsd %xmm0, 296(%rsp)
    vmovsd 288(%r15), %xmm0; vmovsd %xmm0, 304(%rsp)
    vmovsd 344(%r15), %xmm0; vmovsd %xmm0, 312(%rsp)
    # k=1: 232
    vmovsd 232(%r15), %xmm0; vmovsd %xmm0, 320(%rsp)
    vmovsd 288(%r15), %xmm0; vmovsd %xmm0, 328(%rsp)
    vmovsd 344(%r15), %xmm0; vmovsd %xmm0, 336(%rsp)
    vmovsd 400(%r15), %xmm0; vmovsd %xmm0, 344(%rsp)
    # k=2: 288
    vmovsd 288(%r15), %xmm0; vmovsd %xmm0, 352(%rsp)
    vmovsd 344(%r15), %xmm0; vmovsd %xmm0, 360(%rsp)
    vmovsd 400(%r15), %xmm0; vmovsd %xmm0, 368(%rsp)
    vmovsd 456(%r15), %xmm0; vmovsd %xmm0, 376(%rsp)

    # Load 3 gammas (k = -1..1) into stack [rsp + 384 .. 479]
    # Gamma offset = 56*k + 208
    # k=-1: 152
    vmovsd 152(%r15), %xmm0; vmovsd %xmm0, 384(%rsp)
    vmovsd 208(%r15), %xmm0; vmovsd %xmm0, 392(%rsp)
    vmovsd 264(%r15), %xmm0; vmovsd %xmm0, 400(%rsp)
    vmovsd 320(%r15), %xmm0; vmovsd %xmm0, 408(%rsp)
    # k=0: 208
    vmovsd 208(%r15), %xmm0; vmovsd %xmm0, 416(%rsp)
    vmovsd 264(%r15), %xmm0; vmovsd %xmm0, 424(%rsp)
    vmovsd 320(%r15), %xmm0; vmovsd %xmm0, 432(%rsp)
    vmovsd 376(%r15), %xmm0; vmovsd %xmm0, 440(%rsp)
    # k=1: 264
    vmovsd 264(%r15), %xmm0; vmovsd %xmm0, 448(%rsp)
    vmovsd 320(%r15), %xmm0; vmovsd %xmm0, 456(%rsp)
    vmovsd 376(%r15), %xmm0; vmovsd %xmm0, 464(%rsp)
    vmovsd 432(%r15), %xmm0; vmovsd %xmm0, 472(%rsp)

    # Initialize m = 1.0
    vmovapd %ymm15, %ymm1

    # --- j_offset = -1 ---
    vmovupd 0(%rsp), %ymm2        # p_jm2
    vmovupd 32(%rsp), %ymm3       # p_jm1
    vmovupd 96(%rsp), %ymm4       # p_jp1
    vmovupd 128(%rsp), %ymm5      # p_jp2
    vmovupd 384(%rsp), %ymm6      # gamma_j
    vmovupd 64(%rsp), %ymm7       # p_j
    vmovupd 224(%rsp), %ymm8      # u_jm1
    vmovupd 288(%rsp), %ymm9      # u_jp1
    call    compute_f_and_update_m

    # --- j_offset = 0 ---
    vmovupd 32(%rsp), %ymm2       # p_jm2
    vmovupd 64(%rsp), %ymm3       # p_jm1
    vmovupd 128(%rsp), %ymm4      # p_jp1
    vmovupd 160(%rsp), %ymm5      # p_jp2
    vmovupd 416(%rsp), %ymm6      # gamma_j
    vmovupd 96(%rsp), %ymm7       # p_j
    vmovupd 256(%rsp), %ymm8      # u_jm1
    vmovupd 320(%rsp), %ymm9      # u_jp1
    call    compute_f_and_update_m

    # --- j_offset = 1 ---
    vmovupd 64(%rsp), %ymm2       # p_jm2
    vmovupd 96(%rsp), %ymm3       # p_jm1
    vmovupd 160(%rsp), %ymm4      # p_jp1
    vmovupd 192(%rsp), %ymm5      # p_jp2
    vmovupd 448(%rsp), %ymm6      # gamma_j
    vmovupd 128(%rsp), %ymm7      # p_j
    vmovupd 288(%rsp), %ymm8      # u_jm1
    vmovupd 352(%rsp), %ymm9      # u_jp1
    call    compute_f_and_update_m

    # Store m to flat[i..i+3]
    vmovupd %ymm1, (%r13,%r14,8)

    add     $4, %r14
    jmp     .loop_vec

# Subroutine: compute f for current j_offset and update m = min(m, f)
# Inputs: ymm2=p_jm2, ymm3=p_jm1, ymm4=p_jp1, ymm5=p_jp2,
#         ymm6=gamma_j, ymm7=p_j, ymm8=u_jm1, ymm9=u_jp1,
#         ymm1=m, ymm10=1e-99, ymm11=0.85, ymm12=0.75, ymm13=0.1, ymm14=0.5, ymm15=1.0
# Output: ymm1 updated
.align 16
compute_f_and_update_m:
    # d1 = |p_jp1 - p_jm1|
    vmovapd %ymm4, %ymm0
    vsubpd  %ymm3, %ymm0, %ymm0
    vandpd  .abs_mask(%rip), %ymm0, %ymm0      # ymm0 = d1

    # d2 = |p_jp2 - p_jm2|
    vsubpd  %ymm2, %ymm5, %ymm2
    vandpd  .abs_mask(%rip), %ymm2, %ymm2      # ymm2 = d2

    # beta = d1 / max(d2, 1e-99)
    vmaxpd  %ymm10, %ymm2, %ymm2
    vdivpd  %ymm2, %ymm0, %ymm3                # ymm3 = beta

    # z = d1 / (gamma_j * p_j)
    vmulpd  %ymm6, %ymm7, %ymm5                # ymm5 = gamma_j * p_j
    vdivpd  %ymm5, %ymm0, %ymm4                # ymm4 = z

    # f = (0.85 - beta) / 0.1
    vsubpd  %ymm3, %ymm11, %ymm3
    vdivpd  %ymm13, %ymm3, %ymm3
    vmaxpd  .zero_vec(%rip), %ymm3, %ymm3
    vminpd  %ymm15, %ymm3, %ymm3               # ymm3 = f clamped to [0,1]

    # Condition: u_jp1 < u_jm1
    vcmpltpd %ymm8, %ymm9, %ymm0               # ymm0 = mask (true if u_jp1 < u_jm1)

    # f2 = (0.75 - z) / 0.5
    vsubpd  %ymm4, %ymm12, %ymm4
    vdivpd  %ymm14, %ymm4, %ymm4
    vmaxpd  .zero_vec(%rip), %ymm4, %ymm4
    vminpd  %ymm15, %ymm4, %ymm4               # ymm4 = f2 clamped to [0,1]

    # f = max(f, f2) where condition true, else f = 1
    vmaxpd  %ymm4, %ymm3, %ymm5                # ymm5 = max(f, f2)
    vblendvpd %ymm0, %ymm5, %ymm15, %ymm3      # ymm3 = condition ? ymm5 : 1.0

    # m = min(m, f)
    vminpd  %ymm3, %ymm1, %ymm1
    ret

# Scalar loop for remainder (1-3 elements)
.align 16
.scalar_loop:
    mov     %r14, %rax            # i = r14
.scalar_loop_body:
    cmp     %rax, %rbx
    jge     .done

    # Load scalar constants
    vmovsd  .constants(%rip), %xmm10      # 1e-99
    vmovsd  .constants+32(%rip), %xmm11   # 0.85
    vmovsd  .constants+64(%rip), %xmm12   # 0.75
    vmovsd  .constants+96(%rip), %xmm13   # 0.1
    vmovsd  .constants+128(%rip), %xmm14  # 0.5
    vmovsd  .constants+160(%rip), %xmm15  # 1.0

    vmovapd %xmm15, %xmm1                 # m = 1.0

    # Loop j = i-1, i, i+1 (3 iterations)
    mov     $3, %r8
    lea     -1(%rax), %rcx                # j = i-1
.scalar_j_loop:
    # r9 = q + 56*j + 168 (cell j start)
    mov     %rcx, %r9
    imul    $56, %r9, %r9
    add     %r12, %r9
    add     $168, %r9

    # Load required values using offsets from cell j start
    vmovsd  -80(%r9), %xmm2               # p_jm2
    vmovsd  -24(%r9), %xmm3               # p_jm1
    vmovsd   88(%r9), %xmm4               # p_jp1
    vmovsd  144(%r9), %xmm5               # p_jp2
    vmovsd   32(%r9), %xmm6               # p_j
    vmovsd   40(%r9), %xmm7               # gamma_j
    vmovsd  -48(%r9), %xmm8               # u_jm1
    vmovsd   64(%r9), %xmm9               # u_jp1

    # d1 = |p_jp1 - p_jm1|
    vsubsd  %xmm3, %xmm4, %xmm0
    vandpd  .abs_mask(%rip), %xmm0, %xmm0
    # d2 = |p_jp2 - p_jm2|
    vsubsd  %xmm2, %xmm5, %xmm2
    vandpd  .abs_mask(%rip), %xmm2, %xmm2
    # beta = d1 / max(d2, 1e-99)
    vmaxsd  %xmm10, %xmm2, %xmm2
    vdivsd  %xmm2, %xmm0, %xmm3
    # z = d1 / (gamma_j * p_j)
    vmulsd  %xmm6, %xmm7, %xmm5
    vdivsd  %xmm5, %xmm0, %xmm4
    # f = (0.85 - beta) / 0.1
    vsubsd  %xmm3, %xmm11, %xmm3
    vdivsd  %xmm13, %xmm3, %xmm3
    vmaxsd  .zero_vec(%rip), %xmm3, %xmm3
    vminsd  %xmm15, %xmm3, %xmm3
    # Condition: u_jp1 < u_jm1
    vcmpltsd %xmm8, %xmm9, %xmm0
    # f2 = (0.75 - z) / 0.5
    vsubsd  %xmm4, %xmm12, %xmm4
    vdivsd  %xmm14, %xmm4, %xmm4
    vmaxsd  .zero_vec(%rip), %xmm4, %xmm4
    vminsd  %xmm15, %xmm4, %xmm4
    # f = condition ? max(f, f2) : 1.0
    vmaxsd  %xmm4, %xmm3, %xmm5
    vblendvpd %xmm0, %xmm5, %xmm15, %xmm3
    # m = min(m, f)
    vminsd  %xmm3, %xmm1, %xmm1

    inc     %rcx
    dec     %r8
    jnz     .scalar_j_loop

    # Store m to flat[i]
    vmovsd  %xmm1, (%r13,%rax,8)

    inc     %rax
    jmp     .scalar_loop_body

.done:
    add     $512, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size spark_flattening, .-spark_flattening
