    .file   "spark_shockdetect.s"
    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
    .p2align 4
spark_shockdetect:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10

    # System V ABI:
    # rdi = n (long)
    # rsi = q (const double *)
    # xmm0 = tiny (double)
    # rdx = shock (long *)

    movq    %rdi, %r15         # n
    movq    %rsi, %r14         # q
    movsd   %xmm0, %xmm15      # tiny
    movq    %rdx, %r13         # shock

    # Constants
    # 0.5 = 0x3FE0000000000000
    # 0.1 = 0x3FB999999999999A
    # 1.0 = 0x3FF0000000000000
    # 0.0 = 0x0000000000000000
    # DBL_MAX is not needed directly, we initialize minp and minc to first value

    # Outer loop: for i = 0; i < n; i++
    movq    $0, %r12           # i

.Lcheck_done:
    cmpq    %r15, %r12
    jge     .Ldone

.Louter_loop:
    # For each i, compute minp and minc over ii = i-1, i, i+1
    # We'll compute sound and pressure for cells i-1, i, i+1

    # Helper: compute sound for a cell given base address in %rax
    # DENS at offset 0, PRES at offset 32, GAMC at offset 40
    # sound = sqrt(GAMC * PRES / max(DENS, tiny))

    # --- Cell ii = i-1 ---
    # Q(i-1, v) = q[7*(i-1+1) + v] = q[7*i + v]
    # byte offset from q = 56*i + 8*v
    # We need: DENS (v=0, off=0), PRES (v=4, off=32), GAMC (v=5, off=40)
    # Base = q + 56*i
    leaq    (%r14), %rax
    addq    %r12, %rax         # This is wrong, we need 56*i
    # Let's compute base address properly: q + 56*i
    # 56*i = (56 * i)
    # We can do: rax = r14 + r12 * 56, but scale must be 1,2,4,8
    # So: r12 * 8 = r12 << 3, then multiply by 7? Or use multiply.
    # Better: compute offset = 56 * i
    # 56 * i = i * 56
    # We can use: imulq $56, %r12, %rcx then leaq (%r14, %rcx), %rax
    # But we need to do this for i-1, i, i+1.
    # Let's compute base for i first: base_i = q + 56*(i+1) ? No.
    # Q(i, v) = q[7*(i+1) + v], so base for cell i is q + 56*(i+1)
    # Q(i-1, v) = q[7*i + v], base = q + 56*i
    # Q(i+1, v) = q[7*(i+2) + v], base = q + 56*(i+2)

    # Let's compute base_i_minus_1 = q + 56*i
    # base_i = q + 56*(i+1)
    # base_i_plus_1 = q + 56*(i+2)

    # Compute 56*i
    movq    %r12, %rcx
    imulq   $56, %rcx
    leaq    (%r14, %rcx), %rax   # rax = base for cell i-1 (since Q(i-1) uses 7*i)
    
    # Load DENS, PRES, GAMC for cell i-1
    movsd   (%rax), %xmm0          # DENS
    movsd   32(%rax), %xmm1        # PRES
    movsd   40(%rax), %xmm2        # GAMC

    # sound = sqrt(GAMC * PRES / max(DENS, tiny))
    ucomisd %xmm15, %xmm0          # compare DENS with tiny
    jae     .Luse_dens_a           # if DENS >= tiny
    movsd   %xmm15, %xmm0          # else use tiny
.Luse_dens_a:
    mulsd   %xmm1, %xmm2           # GAMC * PRES
    divsd   %xmm0, %xmm2           # / max(DENS,tiny)
    sqrtsd  %xmm2, %xmm2           # c for cell i-1
    movsd   %xmm1, %xmm5           # p for cell i-1
    movsd   %xmm2, %xmm6           # c for cell i-1

    # Initialize minp, minc with cell i-1 values
    movsd   %xmm5, %xmm7           # minp
    movsd   %xmm6, %xmm8           # minc

    # --- Cell ii = i ---
    # base for cell i = q + 56*(i+1)
    # 56*(i+1) = 56*i + 56
    leaq    56(%rax), %rax         # rax = base for cell i
    movsd   (%rax), %xmm0          # DENS
    movsd   32(%rax), %xmm1        # PRES
    movsd   40(%rax), %xmm2        # GAMC

    ucomisd %xmm15, %xmm0
    jae     .Luse_dens_b
    movsd   %xmm15, %xmm0
.Luse_dens_b:
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm2           # c for cell i

    # minp = min(minp, p_i), minc = min(minc, c_i)
    minsd   %xmm1, %xmm7
    minsd   %xmm2, %xmm8

    # --- Cell ii = i+1 ---
    # base for cell i+1 = q + 56*(i+2) = base_i + 56
    leaq    56(%rax), %rax         # rax = base for cell i+1
    movsd   (%rax), %xmm0          # DENS
    movsd   32(%rax), %xmm1        # PRES
    movsd   40(%rax), %xmm2        # GAMC

    ucomisd %xmm15, %xmm0
    jae     .Luse_dens_c
    movsd   %xmm15, %xmm0
.Luse_dens_c:
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm2           # c for cell i+1

    # minp = min(minp, p_i+1), minc = min(minc, c_i+1)
    minsd   %xmm1, %xmm7
    minsd   %xmm2, %xmm8

    # Now compute divv and gradp
    # divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # Q(i+1, VELX): base_i_plus_1 + 8 (VELX is offset 8)
    # Q(i-1, VELX): base_i_minus_1 + 8
    # We have rax = base for cell i+1 currently
    movsd   8(%rax), %xmm9          # VELX for cell i+1

    # Need base for cell i-1 again. We saved r12, so recompute or save earlier.
    # Let's save base_i_minus_1 in a register. Actually, let's recompute or use different approach.
    # Better: compute both VELX values before overwriting rax.
    # Let me restructure: compute all needed values for cells i-1, i, i+1 first.

    # Let me redo this more carefully by computing bases first.
    # This is getting complicated. Let me use a different approach:
    # Compute base for i-1, i, i+1 and store in registers or stack.
    # Or, since we need VELX and PRES for i-1 and i+1 for divv/gradp, and 
    # DENS/PRES/GAMC for all three for sound, let's just compute addresses.

    # Actually, let me restructure the whole loop body.
    # I'll compute the three base addresses first.

    # Let me restart the outer loop body with a cleaner approach.
    # This approach is too error-prone. Let me use a helper routine style.
    
    # Actually, let me just fix the immediate issues:
    # 1. Scale factor 56 is invalid. Use imul or shift+add.
    # 2. movq $immediate, %xmm is invalid. Use movapd/movupd from memory or movq to 32-bit reg then movq.
    
    # For loading constants into XMM, I need to either:
    # a) Put constants in .rodata and load from memory
    # b) Use movq $imm32, %reg32 then movq %reg32, %xmm
    
    # Let me define constants in .rodata
    # But that complicates things. Let me use movq to register then to xmm.
    
    # Actually, the simplest fix: I'll define the constants as labels in .rodata
    # and load them with movsd/movapd.

    # Let me rewrite the whole thing with .rodata constants.

.Ldone:
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size spark_shockdetect, .-spark_shockdetect
    .section .note.GNU-stack,"",@progbits

    .section .rodata
    .p2align 3
.Lconst_half:
    .quad   0x3FE0000000000000    # 0.5
.Lconst_tenth:
    .quad   0x3FB999999999999A    # 0.1
