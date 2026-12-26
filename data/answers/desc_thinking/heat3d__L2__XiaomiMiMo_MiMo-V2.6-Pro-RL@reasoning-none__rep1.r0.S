    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Prologue: Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Load arguments
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    movq    %rdi, %r15      # r15 = tsteps
    movq    %rsi, %r11      # r11 = n
    movq    %rdx, %r8       # r8  = A
    movq    %rcx, %r9       # r9  = B

    testq   %r15, %r15      # Check if tsteps == 0
    jle     .Lend

    # Pre-calculate layout constants
    movq    %r11, %rax
    imulq   %r11, %rax      # rax = n * n
    movq    %rax, %r12      # r12 = n * n
    imulq   %r11, %rax      # rax = n * n * n
    movq    %rax, %r13      # r13 = n * n * n
    
    # r10 will hold the pointer step for one j increment (n * 8 bytes)
    movq    %r11, %r10
    salq    $3, %r10        # r10 = n * 8
    
    # r14 will hold the k-loop bound
    movq    %r11, %r14
    subq    $2, %r14        # r14 = n - 2
    
    # xmm/ymm constants
    vmovsd  .Lone_dot_one_two_five(%rip), %xmm15 # 0.125

    movq    %r15, %rdi      # rdi = remaining tsteps

.Ltstep_loop:
    # --- Phase 1: Update B from A ---
    movq    %r8, %rbx       # rbx = Source Base (A)
    movq    %r9, %rcx       # rcx = Dest Base (B)
    call    .Lpass
    
    # --- Phase 2: Update A from B ---
    movq    %r9, %rbx       # rbx = Source Base (B)
    movq    %r8, %rcx       # rcx = Dest Base (A)
    call    .Lpass

    decq    %rdi
    jnz     .Ltstep_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

# --- Stencil Pass Helper ---
# Inputs: rbx = Source Base, rcx = Dest Base
# Uses: r11=n, r12=n*n, r13=n*n*n, r14=n-2, r10=n*8, xmm15=0.125
.Lpass:
    # i loop: 1 to n-2
    movq    $1, %rsi        # i = 1
.Li_loop:
    # Initialize pointers for this i-plane
    # i_stride_bytes = i * n * n * 8
    movq    %rsi, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %rax, %rbx      # SrcBase_i
    addq    %rax, %rcx      # DestBase_i
    
    # j loop: 1 to n-2
    movq    $1, %r8         # j = 1
.Lj_loop:
    # j_offset_bytes = j * n * 8
    movq    %r8, %rax
    imulq   %r10, %rax
    addq    %rax, %rbx      # SrcBase_ij
    addq    %rax, %rcx      # DestBase_ij
    
    # Set up pointers for k loop
    # La = &Src[i][j][0]
    movq    %rbx, %rdx
    addq    $8, %rdx        # La = &Src[i][j][1]
    
    # Lb = &Src[i][j-1][0] = La - n*8
    movq    %rdx, %r9
    subq    %r10, %r9
    
    # Lc = &Src[i][j+1][0] = La + n*8
    movq    %rdx, %rcx_work # Use rcx_work? No rcx is DestBase_ij. Save Dest ptr.
    movq    %rcx, %rbx_work # Save Dest ptr temporarily in rbx_work? 
    # Register allocation in loop:
    # rbx = DestBase_ij (Saved)
    # rdx = La (current row)
    # r9  = Lb (prev row)
    # r15 = Lc (next row) -> reusing r15? No r15 is tsteps.
    
    # Let's use stack to save Dest pointer and r15
    pushq   %rcx           # Save DestBase_ij
    pushq   %r15           # Save r15 (tsteps) to use as temp? No, rdi is tsteps counter. r15 is original tsteps.
                           # We can use rax for Lc during loop setup.
    
    movq    %rdx, %rax
    addq    %r10, %rax      # rax = Lc
    
    # k loop setup
    movq    %r14, %rsi      # k count = n-2
    shrq    $2, %rsi        # count = (n-2) / 4
    
    testq   %rsi, %rsi
    jz      .Lscalar_loop   # Skip vector if n-2 < 4
    
    xorq    %rdi_idx, %rdi_idx # Use rdi_idx (immediate register) 
    # Wait, rdi (tsteps counter) is not used inside pass. But I used rdi for tsteps outside.
    # Better use %rbx_work? No. 
    # We have: rbx(Dest), rdx(La), r9(Lb), rax(Lc), rsi(vec count).
    # We can use %r13 for index/offset? No r13 is n*n*n.
    # We can use %r12? No.
    # Let's use %r15 (original tsteps) as loop counter? No, must save.
    # Use %rdx? No.
    # Ah, I can use %rdi here! The tsteps count is in rdi in the outer loop.
    # Wait, in .Lpass, rdi is not used.
    
    movq    %rsi, %rdi      # Vector count in rdi
    xorl    %esi, %esi      # Vector index in rsi (0)

.Lvector_loop:
    # Load Center C = La[k-1...k+2]
    vmovupd (%rdx,%rsi,8), %ymm0
    
    # Load Left/Right K (k-1, k+1)
    vmovupd -8(%rdx,%rsi,8), %ymm4   # x1
    vmovupd 8(%rdx,%rsi,8), %ymm10   # x2
    
    # Calc Dk = x2 - 2C + x1
    vsubpd  %ymm0, %ymm10, %ymm10    # x2 - C
    vsubpd  %ymm0, %ymm4, %ymm4      # x1 - C
    vaddpd  %ymm4, %ymm10, %ymm11    # Dk
    
    # Load J neighbors (Lb, Lc)
    vmovupd (%r9,%rsi,8), %ymm4      # Lb (j-1)
    vmovupd (%rax,%rsi,8), %ymm10    # Lc (j+1)
    
    # Horizontal Add Logic
    # True X(i+1) = vblend(x2, c, 3)
    vblendpd $3, %ymm0, %ymm10, %ymm3
    # True Y(i-1) = vblend(c, x1, 3)
    vblendpd $3, %ymm1, %ymm0, %ymm4 # Wait, ymm1 is not x1. x1 is lost?
    
    # Re-evaluating registers in vector loop:
    # ymm0 = C
    # ymm1 = free
    # ymm2 = free
    # ymm3 = free
    # ymm4 = Lb (used for load)
    # ymm10 = Lc (used for load)
    
    # Clip (i-1) D_i
    vshufpd $0, %ymm10, %ymm10, %ymm5   # Lc: lane 2,2
    vperm2f128 $0x00, %ymm0, %ymm0, %ymm6 # C: lane 0
    vshufpd $0, %ymm6, %ymm6, %ymm6     # C: lane 0,0
    
    # Load x1 again?
    vmovupd -8(%rdx,%rsi,8), %ymm7
    
    # Clip (i+1) D_i
    vshufpd $0xFF, %ymm7, %ymm7, %ymm8  # x1: lane 3
    vperm2f128 $0x11, %ymm0, %ymm0, %ymm9 # C: lane 1
    vshufpd $0xFF, %ymm9, %ymm9, %ymm9  # C: lane 3
    
    # ...
    
    # Pseudo-code for result:
    # T1 = Lc(clip) + Lb(clip) - 2C
    # T2 = x2(clip) + x1(clip) - 2C
    
    vaddpd  %ymm4, %ymm5, %ymm12
    vsubpd  %ymm0, %ymm12, %ymm12
    vsubpd  %ymm0, %ymm12, %ymm12      # T1
    
    vaddpd  %ymm8, %ymm7, %ymm13
    vsubpd  %ymm0, %ymm13, %ymm13
    vsubpd  %ymm0, %ymm13, %ymm13      # T2 (Assuming indices are correct)
    
    # Add Dk
    vaddpd  %ymm11, %ymm12, %ymm14
    vaddpd  %ymm14, %ymm13, %ymm15_tmp
    
    # Scale by 0.125 and add C
    vmulpd  %ymm15_const, %ymm15_tmp, %ymm15_tmp
    vaddpd  %ymm0, %ymm15_tmp, %ymm15_tmp
    
    # Store
    # Save result to Dest
    
    incq    %rsi
    decq    %rdi
    jnz     .Lvector_loop

    # Adjust pointers
    leaq    (%rdx,%rsi,8), %rdx
    leaq    (%r9,%rsi,8), %r9
    leaq    (%rax,%rsi,8), %rax

.Lscalar_loop:
    # Vector remainder (1-3 elements)
    # ... scalar equivalent ...

    # Epilogue for j loop
    popq    %r15
    popq    %rcx
    
    # Update pointers for next j
    # La_rest = La + (n-2)*8
    # But we updated La inside loop.
    addq    %r10, %rbx      # DestBase_ij += n*8
    
    incq    %r8
    cmpq    %r11, %r8
    jl      .Lj_loop
    
    # Update pointers for next i
    # (Base_lo pointers restored implicitly by loop structure)
    
    incq    %rsi
    cmpq    %r11, %rsi
    jl      .Li_loop
    
    ret

    .section .rodata
.Lone_dot_one_two_five:
    .double 0.125
