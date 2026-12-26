.globl jacobi1d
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

    mov     %rdi, %r12          # r12 = tsteps
    mov     %rsi, %r13          # r13 = n
    mov     %rdx, %r14          # r14 = A
    mov     %rcx, %r15          # r15 = B

    # Prepare Vector Constants
    movabs  $0x4008000000000000, %rax  # 3.0
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm12       # ymm12 = [3.0, 3.0, 3.0, 3.0] (as doubles)

    # Check if n < 3 to skip work
    cmp     $3, %r13
    jl      .L_full_ret

    # Loop over tsteps
.L_tsteps_loop:
    dec     %r12
    js      .L_full_ret             # if tsteps < 0 break (tsteps >= 1 expected)

    # ==========================================================
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # ==========================================================

    # Calculate limit for vector loop: we need to load A[i-1], A[i], A[i+1] for the block [i..i+3]
    # So we need i+3 < n => i < n-3. i is the vector counter index.
    mov     %r13, %rax
    sub     $3, %rax                # rax = n - 3 (Limit for vector loop i)
    
    xor     %r11, %r11              # i_v = 0 (vector counter)
    
    cmp     %r11, %rax
    jle     .L_phase1_scalar        # If n-3 <= 0 (i.e. n < 4/3), skip vector

    # Load Base Pointers
    lea     8(%r14),  %rdi          # &A[1] = &A[i_v]
    lea     8(%r15),  %r10          # &B[1] = &Dest

    # Vector Loop (Processing 4 doubles per iteration)
.L_phase1_vec:
    # rdi points to &A[i_v+1]
    vmovupd -8(%rdi), %ymm0         # Load A[i_v-1 .. i_v+2]
    vmovupd (%rdi), %ymm1           # Load A[i_v .. i_v+3]
    vmovupd 8(%rdi), %ymm3          # Load A[i_v+1 .. i_v+4]
    
    vaddpd  %ymm0, %ymm1, %ymm2     # A[i-1]+A[i] ...
    vaddpd  %ymm3, %ymm2, %ymm1     # triple sum
    
    vdivpd  %ymm12, %ymm1, %ymm1    # / 3.0
    
    vmovupd %ymm1, (%r10)           # Store to B[i]
    
    add     $32, %rdi
    add     $32, %r10
    add     $4, %r11
    
    cmp     %rax, %r11              # rax is n-3
    jl      .L_phase1_vec

    # Sync scalar loop counter
.L_phase1_scalar:
    # r11 is the current vectorized index count (count of elements)
    # Recalculate pointers for scalar based on r11
    lea     0(%r14, %r11, 8), %r8   # r8 = &A[r11]
    lea     0(%r15, %r11, 8), %r9   # r9 = &B[r11]
    
    # Limit is n-2 elements total (indices 1 to n-2)
    mov     %r13, %rax
    sub     $2, %rax

.L_phase1_scalar_lp:
    cmp     %rax, %r11
    jge     .L_phase1_done
    
    vmovsd  (%r8), %xmm0            # A[r11]
    vaddsd  -8(%r8), %xmm0, %xmm0   # A[r11-1]
    vaddsd  8(%r8), %xmm0, %xmm0    # A[r11+1]
    
    vdivsd  %xmm12, %xmm0, %xmm0    # / 3.0
    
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
    
    # Vector Limit
    mov     %r13, %rax
    sub     $3, %rax
    cmp     %r11, %rax
    jle     .L_phase2_scalar

    # Pointers
    lea     8(%r15), %rdi           # &B[1]
    lea     8(%r14), %r10           # &A[1]

.L_phase2_vec:
    vmovupd -8(%rdi), %ymm0         # B[i_v-1 .. i_v+2]
    vmovupd (%rdi), %ymm1           # B[i_v .. i_v+3]
    vmovupd 8(%rdi), %ymm3          # B[i_v+1 .. i_v+4]
    
    vaddpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm1
    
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
    vaddsd  -8(%r8), %xmm0, %xmm0
    vaddsd  8(%r8), %xmm0, %xmm0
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
