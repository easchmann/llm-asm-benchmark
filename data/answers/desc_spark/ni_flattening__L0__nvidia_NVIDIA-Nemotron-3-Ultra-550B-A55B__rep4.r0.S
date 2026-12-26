.section .rodata
.align 32
c0_85:      .double 0.85
c0_10:      .double 0.10
c0_75:      .double 0.75
c0_50:      .double 0.50
c1_0:       .double 1.0
c1e_99:     .double 1e-99
c0_0:       .double 0.0
abs_mask:   .quad   0x7fffffffffffffff

.section .text
.align 16
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    # Load constants into xmm registers
    vmovsd  xmm0, c0_85(%rip)      # 0.85
    vmovsd  xmm1, c0_10(%rip)      # 0.10
    vmovsd  xmm2, c0_75(%rip)      # 0.75
    vmovsd  xmm3, c0_50(%rip)      # 0.50
    vmovsd  xmm4, c1_0(%rip)       # 1.0
    vmovsd  xmm5, c1e_99(%rip)     # 1e-99
    vmovsd  xmm6, c0_0(%rip)       # 0.0
    vmovq   xmm13, abs_mask(%rip)  # absolute value mask

    # Loop setup
    mov     rcx, rdi               # rcx = n
    shr     rcx, 2                 # rcx = n / 4 (number of 4-cell iterations)
    xor     r8, r8                 # r8 = 7*i (offset in doubles)
    xor     r9, r9                 # r9 = i (cell index)
    test    rcx, rcx
    jz      .cleanup

.align 16
.loop4:
    # Process 4 cells: i, i+1, i+2, i+3
    # Base addresses: q_base = rsi + r8*8, flat_base = rdx + r9*8
    # Offsets for q loads (in bytes) for cell k: add 56*k to base displacements

    # --- Cell 0 (k=0) ---
    vmovsd  xmm7,  32(rsi,r8,8)    # p_m2
    vmovsd  xmm8,  88(rsi,r8,8)    # p_m1
    vmovsd  xmm9, 200(rsi,r8,8)    # p_p1
    vmovsd  xmm10,256(rsi,r8,8)    # p_p2
    vsubsd  xmm11, xmm9, xmm8      # dp = p_p1 - p_m1
    vsubsd  xmm12, xmm10, xmm7     # dp2 = p_p2 - p_m2
    vandpd  xmm11, xmm11, xmm13    # |dp|
    vandpd  xmm12, xmm12, xmm13    # |dp2|
    vmaxsd  xmm12, xmm12, xmm5     # max(dp2, 1e-99)
    vdivsd  xmm11, xmm11, xmm12    # b = dp / dp2
    vmovsd  xmm14, 152(rsi,r8,8)   # gamma
    vmovsd  xmm15, 144(rsi,r8,8)   # pres
    vmulsd  xmm12, xmm14, xmm15    # gamma * pres
    vdivsd  xmm12, xmm11, xmm12    # z = dp / (gamma*pres)
    vsubsd  xmm11, xmm0, xmm11     # 0.85 - b
    vdivsd  xmm11, xmm11, xmm1     # a = (0.85 - b)/0.10
    vmaxsd  xmm11, xmm11, xmm6     # max(a,0)
    vminsd  xmm11, xmm11, xmm4     # min(a,1)
    vmovsd  xmm14, 120(rsi,r8,8)   # velx
    vmovsd  xmm15, 176(rsi,r8,8)   # velxp1
    vcmpltpd xmm7, xmm15, xmm14    # mask = (velxp1 < velx)
    vsubsd  xmm15, xmm2, xmm12     # 0.75 - z
    vdivsd  xmm15, xmm15, xmm3     # fz = (0.75 - z)/0.50
    vmaxsd  xmm15, xmm15, xmm6     # max(fz,0)
    vminsd  xmm15, xmm15, xmm4     # min(fz,1)
    vmaxsd  xmm15, xmm11, xmm15    # max(a, fz)
    vblendvpd xmm15, xmm4, xmm15, xmm7  # if mask then max(a,fz) else 1.0
    vmovsd  0(rdx,r9,8), xmm15     # flat[i] = f

    # --- Cell 1 (k=1) ---
    vmovsd  xmm7,  88(rsi,r8,8)    # p_m2 (32+56)
    vmovsd  xmm8, 144(rsi,r8,8)    # p_m1 (88+56)
    vmovsd  xmm9, 256(rsi,r8,8)    # p_p1 (200+56)
    vmovsd  xmm10,312(rsi,r8,8)    # p_p2 (256+56)
    vsubsd  xmm11, xmm9, xmm8
    vsubsd  xmm12, xmm10, xmm7
    vandpd  xmm11, xmm11, xmm13
    vandpd  xmm12, xmm12, xmm13
    vmaxsd  xmm12, xmm12, xmm5
    vdivsd  xmm11, xmm11, xmm12
    vmovsd  xmm14, 208(rsi,r8,8)   # gamma (152+56)
    vmovsd  xmm15, 200(rsi,r8,8)   # pres (144+56)
    vmulsd  xmm12, xmm14, xmm15
    vdivsd  xmm12, xmm11, xmm12
    vsubsd  xmm11, xmm0, xmm11
    vdivsd  xmm11, xmm11, xmm1
    vmaxsd  xmm11, xmm11, xmm6
    vminsd  xmm11, xmm11, xmm4
    vmovsd  xmm14, 176(rsi,r8,8)   # velx (120+56)
    vmovsd  xmm15, 232(rsi,r8,8)   # velxp1 (176+56)
    vcmpltpd xmm7, xmm15, xmm14
    vsubsd  xmm15, xmm2, xmm12
    vdivsd  xmm15, xmm15, xmm3
    vmaxsd  xmm15, xmm15, xmm6
    vminsd  xmm15, xmm15, xmm4
    vmaxsd  xmm15, xmm11, xmm15
    vblendvpd xmm15, xmm4, xmm15, xmm7
    vmovsd  8(rdx,r9,8), xmm15     # flat[i+1]

    # --- Cell 2 (k=2) ---
    vmovsd  xmm7, 144(rsi,r8,8)    # p_m2 (32+112)
    vmovsd  xmm8, 200(rsi,r8,8)    # p_m1 (88+112)
    vmovsd  xmm9, 312(rsi,r8,8)    # p_p1 (200+112)
    vmovsd  xmm10,368(rsi,r8,8)    # p_p2 (256+112)
    vsubsd  xmm11, xmm9, xmm8
    vsubsd  xmm12, xmm10, xmm7
    vandpd  xmm11, xmm11, xmm13
    vandpd  xmm12, xmm12, xmm13
    vmaxsd  xmm12, xmm12, xmm5
    vdivsd  xmm11, xmm11, xmm12
    vmovsd  xmm14, 264(rsi,r8,8)   # gamma (152+112)
    vmovsd  xmm15, 256(rsi,r8,8)   # pres (144+112)
    vmulsd  xmm12, xmm14, xmm15
    vdivsd  xmm12, xmm11, xmm12
    vsubsd  xmm11, xmm0, xmm11
    vdivsd  xmm11, xmm11, xmm1
    vmaxsd  xmm11, xmm11, xmm6
    vminsd  xmm11, xmm11, xmm4
    vmovsd  xmm14, 232(rsi,r8,8)   # velx (120+112)
    vmovsd  xmm15, 288(rsi,r8,8)   # velxp1 (176+112)
    vcmpltpd xmm7, xmm15, xmm14
    vsubsd  xmm15, xmm2, xmm12
    vdivsd  xmm15, xmm15, xmm3
    vmaxsd  xmm15, xmm15, xmm6
    vminsd  xmm15, xmm15, xmm4
    vmaxsd  xmm15, xmm11, xmm15
    vblendvpd xmm15, xmm4, xmm15, xmm7
    vmovsd  16(rdx,r9,8), xmm15    # flat[i+2]

    # --- Cell 3 (k=3) ---
    vmovsd  xmm7, 200(rsi,r8,8)    # p_m2 (32+168)
    vmovsd  xmm8, 256(rsi,r8,8)    # p_m1 (88+168)
    vmovsd  xmm9, 368(rsi,r8,8)    # p_p1 (200+168)
    vmovsd  xmm10,424(rsi,r8,8)    # p_p2 (256+168)
    vsubsd  xmm11, xmm9, xmm8
    vsubsd  xmm12, xmm10, xmm7
    vandpd  xmm11, xmm11, xmm13
    vandpd  xmm12, xmm12, xmm13
    vmaxsd  xmm12, xmm12, xmm5
    vdivsd  xmm11, xmm11, xmm12
    vmovsd  xmm14, 320(rsi,r8,8)   # gamma (152+168)
    vmovsd  xmm15, 312(rsi,r8,8)   # pres (144+168)
    vmulsd  xmm12, xmm14, xmm15
    vdivsd  xmm12, xmm11, xmm12
    vsubsd  xmm11, xmm0, xmm11
    vdivsd  xmm11, xmm11, xmm1
    vmaxsd  xmm11, xmm11, xmm6
    vminsd  xmm11, xmm11, xmm4
    vmovsd  xmm14, 288(rsi,r8,8)   # velx (120+168)
    vmovsd  xmm15, 344(rsi,r8,8)   # velxp1 (176+168)
    vcmpltpd xmm7, xmm15, xmm14
    vsubsd  xmm15, xmm2, xmm12
    vdivsd  xmm15, xmm15, xmm3
    vmaxsd  xmm15, xmm15, xmm6
    vminsd  xmm15, xmm15, xmm4
    vmaxsd  xmm15, xmm11, xmm15
    vblendvpd xmm15, xmm4, xmm15, xmm7
    vmovsd  24(rdx,r9,8), xmm15    # flat[i+3]

    # Advance to next group of 4 cells
    add     r8, 28                 # 7*4 = 28 doubles
    add     r9, 4                  # 4 cells
    dec     rcx
    jnz     .loop4

.cleanup:
    # Handle remaining 0-3 cells
    mov     rcx, rdi
    and     rcx, 3                 # rcx = n % 4
    test    rcx, rcx
    jz      .done

.align 16
.process_cell:
    # Single cell at current r8, r9
    vmovsd  xmm7,  32(rsi,r8,8)
    vmovsd  xmm8,  88(rsi,r8,8)
    vmovsd  xmm9, 200(rsi,r8,8)
    vmovsd  xmm10,256(rsi,r8,8)
    vsubsd  xmm11, xmm9, xmm8
    vsubsd  xmm12, xmm10, xmm7
    vandpd  xmm11, xmm11, xmm13
    vandpd  xmm12, xmm12, xmm13
    vmaxsd  xmm12, xmm12, xmm5
    vdivsd  xmm11, xmm11, xmm12
    vmovsd  xmm14, 152(rsi,r8,8)
    vmovsd  xmm15, 144(rsi,r8,8)
    vmulsd  xmm12, xmm14, xmm15
    vdivsd  xmm12, xmm11, xmm12
    vsubsd  xmm11, xmm0, xmm11
    vdivsd  xmm11, xmm11, xmm1
    vmaxsd  xmm11, xmm11, xmm6
    vminsd  xmm11, xmm11, xmm4
    vmovsd  xmm14, 120(rsi,r8,8)
    vmovsd  xmm15, 176(rsi,r8,8)
    vcmpltpd xmm7, xmm15, xmm14
    vsubsd  xmm15, xmm2, xmm12
    vdivsd  xmm15, xmm15, xmm3
    vmaxsd  xmm15, xmm15, xmm6
    vminsd  xmm15, xmm15, xmm4
    vmaxsd  xmm15, xmm11, xmm15
    vblendvpd xmm15, xmm4, xmm15, xmm7
    vmovsd  0(rdx,r9,8), xmm15

    add     r8, 7
    inc     r9
    dec     rcx
    jnz     .process_cell

.done:
    ret

.size ni_flattening, .-ni_flattening
