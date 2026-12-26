    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
.Lconst_3.0:
    .quad 0x4008000000000000  # 3.0

    .text
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # We must preserve rbx and r12 (callee-saved).
    # Use only caller-saved registers for working storage.

    # total half-steps = 2 * tsteps -> store in rax? No, rax is used in loops.
    # Let's pick registers:
    # Input: rdi (tsteps), rsi (n), rdx (A), rcx (B)
    # We can destroy: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # We must save/restore: rbx, rbp, r12-r15

    # Let's use:
    # r8  = remaining half-steps (2 * tsteps)
    # r9  = n - 1 (scalar loop end)
    # r10 = vec_end (for vector loop)
    # rax = current index i
    # rdx = source pointer
    # rcx = destination pointer
    # r11 = temp for address computation
    # ymm2 = 3.0
    # ymm0, ymm1, ymm3 = temps

    # Save caller-saved? No, we just don't touch callee-saved.
    # But wait, do we use r12 or rbx? In the previous attempt we did.
    # Let's avoid r12 and rbx entirely.

    # Calculate 2 * tsteps into r8
    mov %rdi, %r8
    sal $1, %r8            # r8 = 2 * tsteps

    # Calculate n - 1 into r9
    mov %rsi, %r9
    sub $1, %r9            # r9 = n - 1

    # Calculate vec_end = 1 + ((n-2) & ~3)
    # n is in rsi still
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

    # Load src[i-1 .. i+2] from rdx + 8*i - 8
    lea -8(%r11), %rax     # reuse rax for offset? No, rax holds i.
                           # Let's use r11 for base offset, and compute addresses directly.
                           # Actually, we can just use r11 as the byte offset.
    
    # Address 1: rdx + r11 - 8
    vmovupd -8(%rdx, %r11), %ymm0
    
    # Address 2: rdx + r11
    vmovupd (%rdx, %r11), %ymm1
    
    # Address 3: rdx + r11 + 8
    vmovupd 8(%rdx, %r11), %ymm3
    
    # ymm0 = ymm0 + ymm1 + ymm3
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0
    
    # Store to dst + 8*i (rcx + r11)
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
    vmovsd (%rdx, %r11), %xmm0      # src[i]
    vmovsd -8(%rdx, %r11), %xmm1    # src[i-1]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%rdx, %r11), %xmm1     # src[i+1]
    vaddsd %xmm1, %xmm0, %xmm0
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
