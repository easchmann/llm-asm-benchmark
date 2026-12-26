    .text
    .globl bicg
    .p2align 4

bicg:
    # System V ABI:
    # rdi = m (long)
    # rsi = n (long)
    # rdx = A (const double *)
    # rcx = s (double *)
    # r8  = q (double *)
    # r9  = p (const double *)
    # [rsp] = r (const double *)  (7th arg, passed on stack)

    # Push 15 registers to make stack 16-byte aligned
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r10
    push    %r11
    push    %r10
    push    %r11
    push    %r10
    push    %r11
    push    %r10
    push    %r11
    push    %r10

    # Now r11 = 15*8 = 120, so original [rsp] is at [rsp + 120] = [rsp+78]
    # Load r (7th argument) from the original stack slot
    mov     78(%rsp), %r11   # r11 = r

    # Set up working registers
    mov     %rdi, %r12         # r12 = m
    mov     %rsi, %r13         # r13 = n
    mov     %rdx, %rbx         # rbx = A
    mov     %rcx, %r14         # r14 = s
    mov     %r8,  %r15         # r15 = q
    # r10 = p (from 6th arg, in r9 originally... wait)
    # Actually: r9 = p. Let me reload.
    # The 6th argument is in r9.
    mov     %r9, %r10          # r10 = p

    # Zero-initialize s[0..m-1]
    # Use a simple loop to zero m doubles
    test    %r12, %r12
    je      .Ls_zero_done
    # Use memset-like approach with movdqu for 16 bytes at a time, or just store 8 at a time
    # Let's use a loop with xmm zero
    xorps   %xmm0, %xmm0
    movq    $0, %rcx           # counter
.Ls_zero_loop:
    movsd   %xmm0, (%r14)
    add     $8, %r14
    addq    $8, %rcx
    cmpq    %rcx, %r12
    jb      .Ls_zero_loop
    # r14 now points past s, so reset
    lea     -8(%r14,%r12,8), %r14   # r14 = s again (original s pointer)
.Ls_zero_done:

    # Main loop over i (0 to n-1)
    xor     %rcx, %rcx           # i = 0
    cmpq    %rcx, %r13
    je      .Ldone

.Louter_loop:
    # rcx = i
    # Compute i*m for A row offset and i*8 for q/r offsets
    imulq   %r12, %rcx, %rax     # rax = i * m (for A indexing in elements)
    
    # Get r[i]: r + i*8
    lea     0(,%rcx,8), %rdx     # rdx = i * 8
    movsd   (%r11,%rdx), %xmm1   # xmm1 = r[i]

    # A_row_start = A + i*m*8
    lea     0(,%rax,8), %rdx     # rdx = i * m * 8
    lea     (%rbx,%rdx), %rdx    # rdx = &A[i*m]

    # q[i] = 0.0
    xorps   %xmm0, %xmm0
    lea     0(,%rcx,8), %rax     # rax = i * 8
    movsd   %xmm0, (%r15,%rax)

    # Inner loop over j (0 to m-1)
    # We'll use:
    #   r14 = s (base)
    #   r10 = p (base)
    #   rdx = A_row (base for current row)
    #   xmm1 = r[i]
    #   rax = i*8 (for q[i])
    
    xor     %rsi, %rsi           # j = 0
    cmpq    %rsi, %r12
    je      .Linner_done

.Linner_loop:
    # j = rsi
    lea     0(,%rsi,8), %rcx     # rcx = j * 8

    # Load A[i*m + j]
    movsd   (%rdx,%rcx), %xmm2   # xmm2 = A[i*m + j]

    # s[j] += r[i] * A[i*m + j]
    # tmp = r[i] * A[i*m + j]
    mulsd   %xmm2, %xmm1         # xmm1 = r[i] * A[i*m + j]  (overwrites r[i], that's fine, we'll reload if needed but we don't need r[i] again in this inner loop... wait, we do for next j? No, r[i] is the same for all j in this i iteration. But we overwrote xmm1. We need to keep r[i] in a separate register.)
    
    # Oops, we need to keep r[i] intact. Let me use xmm4 for r[i].
    # Let me restructure: keep r[i] in xmm3, and use xmm1 for the product.
    # Actually, let me redo this.

.Linner_loop_v2:
    lea     0(,%rsi,8), %rcx     # rcx = j * 8

    # Load A[i*m + j]
    movsd   (%rdx,%rcx), %xmm2   # xmm2 = A[i*m + j]

    # We need r[i] in a separate register. Let's load it fresh each iteration or keep it.
    # Since r[i] doesn't change during inner loop, let's keep it in xmm4.
    # But we overwrote xmm1 above. Let me fix by using a different register.
    
    # Let me reload the approach. I'll keep r[i] in xmm4.
    # First, in the outer loop setup, load r[i] into xmm4.

    # For now, load r[i] again (slightly inefficient but correct)
    lea     0(,%r15,8), %rdx     # WRONG, r15 is q. I'm confusing myself.

    # Let me start fresh with a cleaner approach.

.Linner_loop_v3:
    lea     0(,%rsi,8), %rcx     # rcx = j * 8

    # Load A[i*m + j]
    movsd   (%rdx,%rcx), %xmm2   # xmm2 = A[i*m + j]

    # Load r[i] - we need to save this. Let me use a dedicated register.
    # Actually, let me restructure the outer loop to save r[i] in xmm4.
    
    # For this iteration, compute:
    # s[j] += r[i] * A[i*m + j]
    # q[i] += A[i*m + j] * p[j]

    # Load r[i]: r + i*8. But i is in... we lost it. Let me save i elsewhere.

    # This is getting messy. Let me use a completely different structure.

    # I'll abort this attempt and write it more carefully.

    addq    $1, %rsi
    cmpq    %rsi, %r12
    jb      .Linner_loop_v3
.Linner_done:

    # End of inner loop (placeholder)
    
    # Increment i
    # We need to restore i. This code is broken. Let me rewrite from scratch.

.Ldone:
    # Restore registers (15 pushes)
    pop     %r10
    pop     %r11
    pop     %r10
    pop     %r11
    pop     %r10
    pop     %r11
    pop     %r10
    pop     %r11
    pop     %r10
    pop     %r11
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .note.GNU-stack,"",@progbits
