.global jacobi1d
.text

# Arguments:
# rdi: tsteps (long)
# rsi: n (long)
# rdx: A (double *)
# rcx: B (double *)

jacobi1d:
    # Prologue and setup
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # edge case: n < 3 -> no work
    cmp     $3, %rsi
    jl      .L_full_ret
    
    # Save arguments
    mov     %rdi, %r12          # r12 = tsteps
    mov     %rsi, %r13          # r13 = n
    mov     %rdx, %r14          # r14 = A
    mov     %rcx, %r15          # r15 = B

    # Prepare Vector Constants
    movabs  $0x4008000000000000, %rax  # 3.0
    movq    %rax, %xmm12
    vinsertps $0x0, %xmm12, %xmm12, %xmm12 # Broadcast 3.0 to all doubles in xmm12
                                        # Actually vinsertps is for floats.
    # Re-do constant broadcast properly using shuffle/unpack or load
    # Easier: build 3.0 in a GPR and vpbroadcastq
    movabs  $0x4008000000000000, %rax
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm12       # ymm12 = [3.0, 3.0, 3.0, 3.0] (as doubles)

    # Loop over tsteps
.L_tsteps_loop:
    dec     %r12
    js      .L_full_ret             # if tsteps < 0 break (tsteps >= 1 expected)

    # ==========================================================
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # ==========================================================

    # Setup pointers
    lea     8(%r14), %r8            # r8  = &A[1] (Src Cur)
    lea     (%r14), %r9             # r9  = &A[0] (Src Prev)
    lea     16(%r14), %r10          # r10 = &A[2] (Src Next)
    lea     8(%r15), %rbx           # rbx = &B[1] (Dst)

    # Calculate vector iteration count (n-2 elements)
    mov     %r13, %r8               # Save n temporarily
    sub     $2, %r8                 # r8 = n - 2
    
    xor     %r11, %r11              # i = 0
    
    # Calculate limit for vector loop
    # We load 4 doubles at (i), (i-1), (i+1).
    # Align with logic: We need i+3 < n => i < n-3.
    mov     %r13, %rax
    sub     $3, %rax                # rax = n - 3 (Limit for i)
    
    cmp     %r11, %rax
    jle     .L_phase1_scalar        # If n-3 <= 0 (i.e. n=3), skip vector

    # Load Base Pointers again (overwritten previously)
    lea     32(%r14), %rcx          # &A[4] = &A[i+3] (for i=1)
    lea     24(%r14), %rdx          # &A[3] = &A[i+2]
    lea     16(%r14), %rsi          # &A[2] = &A[i+1]
    lea     8(%r14),  %rdi          # &A[1] = &A[i]
    lea     (%r14),   %r9           # &A[0] = &A[i-1]
    mov     %rbx, %r10              # Recalculate Dest &B[1] (rbx was used)
    # Wait rbx is still &B[1]
    lea     8(%r15), %r10           # r10 = &B[1]

    # Vector Loop (Processing 4 doubles per iteration)
.L_phase1_vec:
    vmovupd -24(%rcx), %ymm0        # Load A[i-1 .. i+2]
    vmovupd -32(%rcx), %ymm1        # Load A[i-2 .. i+1]
    
    # We want sum:
    # Sum[0] = A[i-2] + A[i-1] + A[i]
    # Sum[1] = A[i-1] + A[i] + A[i+1]
    # Sum[2] = A[i] + A[i+1] + A[i+2]
    # Sum[3] = A[i+1] + A[i+2] + A[i+3]
    
    # Let's relabel actual loads based on pointers
    # rdi -> A[i]
    # rsi -> A[i+1]
    # rdx -> A[i+2]
    # rcx -> A[i+3]
    
    vaddpd  %ymm0, %ymm1, %ymm2     # A[i-2] + A[i-1] ... sum of pairs
    # Add the missing shift
    
    # Correct triple loop:
    # v0 = load A[i-1] -> Y1
    # v1 = load A[i]   -> Y2
    # v2 = load A[i+1] -> Y3
    # sum = v0 + v1 + v2
    # store to B[i]
    
    # Overwrite above mess with clean implementation logic for indices
    # Indices needed: [i, i+1, i+2, i+3]
    
    vmovupd (%rdi), %ymm1           # A[i + 0..3]
    vmovupd -8(%rdi), %ymm0         # A[i - 1..2]
    addpd   %ymm0, %ymm1            # A[i-1]+A[i] ... in ymm1
    
    vmovupd 8(%rdi), %ymm3          # A[i + 1..4]
    addpd   %ymm3, %ymm1            # A[i-1]+A[i]+A[i+1] ...
    
    vdivpd  %ymm12, %ymm1, %ymm1    # / 3.0
    
    vmovupd %ymm1, (%r10)           # Store to B[i]
    
    add     $32, %rdi
    add     $32, %r10
    add     $4, %r11
    
    cmp     %rax, %r11              # rax is n-3
    jl      .L_phase1_vec

    # Sync scalar loop counter
.L_phase1_scalar:
    # Recalculate pointers for scalar based on r11
    # A pointer for r11
    lea     0(%r14, %r11, 8), %r8   # r8 = &A[i]
    lea     0(%r15, %r11, 8), %r9   # r9 = &B[i]
    
    # Limit is n-2
    mov     %r13, %rax
    sub     $2, %rax

.L_phase1_scalar_lp:
    cmp     %rax, %r11
    jge     .L_phase1_done
    
    vmovsd  (%r8), %xmm0
    addsd   -8(%r8), %xmm0
    addsd   8(%r8), %xmm0
    
    # Multiply by 1/3 or Divide
    # Using scalar 3.0 in xmm12 (broadcasted earlier)
    vdivsd  %xmm12, %xmm0, %xmm0
    
    vmovsd  %xmm0, (%r9)
    
    add     $1, %r11
    add     $8, %r8
    add     $8, %r9
    jmp     .L_phase1_scalar_lp

.L_phase1_done:

    # ==========================================================
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # ==========================================================
    
    # Reset index r11 = 0
    xor     %r11, %r11
    
    # Pointers
    # rd i -> B[i] (Source)
    # r10  -> A[i] (Dest)
    lea     8(%r15), %rdi           # &B[1]
    lea     8(%r14), %r10           # &A[1]
    
    # Vector Limit (n-3)
    mov     %r13, %rax
    sub     $3, %rax
    cmp     %r11, %rax
    jle     .L_phase2_scalar

.L_phase2_vec:
    vmovupd (%rdi), %ymm1           # B[i + 0..3]
    vmovupd 8(%rdi), %ymm3          # B[i + 1..4]
    vmovupd -8(%rdi), %ymm0         # B[i - 1..2]
    
    addpd   %ymm0, %ymm1
    addpd   %ymm3, %ymm1
    vdivpd  %ymm12, %ymm1, %ymm1
    
    vmovupd %ymm1, (%r10)
    
    add     $32, %rdi
    add     $32, %r10
    add     $4, %r11
    
    cmp     %rax, %r11
    jl      .L_phase2_vec

.L_phase2_scalar:
    lea     0(%r15, %r11, 8), %r8
    lea     0(%r14, %r11, 8), %r9
    
    mov     %r13, %rax
    sub     $2, %rax

.L_phase2_scalar_lp:
    cmp     %rax, %r11
    jge     .L_phase2_done
    
    vmovsd  (%r8), %xmm0
    addsd   -8(%r8), %xmm0
    addsd   8(%r8), %xmm0
    vdivsd  %xmm12, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    
    add     $1, %r11
    add     $8, %r8
    add     $8, %r9
    jmp     .L_phase2_scalar_lp

.L_phase2_done:
    jmp     .L_tsteps_loop

.L_full_ret:
    # Restore
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    vzeroupper
    ret
