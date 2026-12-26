.text
.globl ni_faceflux
.type ni_faceflux, @function

    .section .rodata
C_e99:    .double 1e-99
C_e36:    .double 1e-36
C_0_10:   .double 0.10
C_0_85:   .double 0.85
C_0_50:   .double 0.50
C_0_75:   .double 0.75
C_0_3:    .double 0.3
C_0_6:    .double 0.6
C_0_1:    .double 0.1
C_13_12:  .double 13.0/12.0
C_0_25:   .double 0.25
C_0_5:    .double 0.5
C_1_0:    .double 1.0
C_2_0:    .double 2.0
C_3_0:    .double 3.0
C_4_0:    .double 4.0
C_5_0:    .double 5.0
C_6_0:    .double 6.0
C_7_0:    .double 7.0
C_11_0:   .double 11.0
C_13_0:   .double 13.0
C_0_0:    .double 0.0
    .section .text

ni_faceflux:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    push r11
    push r10
    mov rbp, rsp
    sub rsp, 8192

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx
    mov [rbp-32], rcx
    mov [rbp-40], r8
    movsd [rbp-48], xmm0
    movsd [rbp-56], xmm1
    movsd [rbp-64], xmm2
    movsd [rbp-72], xmm3

    mov r10, [rbp-8]       # n
    mov r11, [rbp-16]      # q
    mov r12, [rbp-24]      # shock
    mov r13, [rbp-40]      # flux
    mov r14, [rbp-32]      # hybrid

    test r10, r10
    jle .done

    # Temporary storage on stack:
    # T0-T15 at rbp-96 + i*8 (each 8 bytes)
    # flat at rbp-2048 + (c+1)*8
    # left at rbp-4096 + (c+1)*56 + k*8
    # right at rbp-6144 + (c+1)*56 + k*8

    # Step 1: Compute flat[c] for c=-1..n
    mov r15, -1
.floop:
    # c = r15
    # Compute d1 = |p[c+1]-p[c-1]|
    mov rax, r15
    add rax, 4
    imul rax, 56
    add rax, r11
    movsd xmm4, [rax+32]      # p[c+1]
    mov rax, r15
    add rax, 2
    imul rax, 56
    add rax, r11
    movsd xmm5, [rax+32]      # p[c-1]
    subsd xmm4, xmm5
    movsd [rbp-96], xmm4      # T0 = p[c+1]-p[c-1]
    # fabs: T0
    movsd xmm4, [rbp-96]
    # Use sqrt(x*x)
    mulsd xmm4, [rbp-96]
    sqrtsd xmm4, xmm4
    movsd [rbp-104], xmm4     # T1 = d1

    # d2 = |p[c+2]-p[c-2]|
    mov rax, r15
    add rax, 5
    imul rax, 56
    add rax, r11
    movsd xmm4, [rax+32]      # p[c+2]
    mov rax, r15
    add rax, 1
    imul rax, 56
    add rax, r11
    movsd xmm5, [rax+32]      # p[c-2]
    subsd xmm4, xmm5
    movsd [rbp-112], xmm4
    movsd xmm4, [rbp-112]
    mulsd xmm4, [rbp-112]
    sqrtsd xmm4, xmm4
    movsd [rbp-120], xmm4     # T3 = d2

    # max(d2, 1e-99)
    movsd xmm4, [rbp-120]
    movsd xmm5, [C_e99]
    ucomisd xmm4, xmm5
    ja .d2big
    movsd [rbp-120], xmm5
.d2big:
    # b = d1 / max(d2,1e-99)
    movsd xmm4, [rbp-104]
    movsd xmm5, [rbp-120]
    divsd xmm4, xmm5
    movsd [rbp-128], xmm4     # T4 = b

    # z = d1 / (gamma[c]*p[c])
    mov rax, r15
    add rax, 3
    imul rax, 56
    add rax, r11
    movsd xmm4, [rax+40]      # gamma[c]
    movsd xmm5, [rax+32]      # p[c]
    mulsd xmm4, xmm5
    movsd [rbp-136], xmm4
    movsd xmm4, [rbp-104]
    movsd xmm5, [rbp-136]
    divsd xmm4, xmm5
    movsd [rbp-144], xmm4     # T5 = z

    # a = max(0, min(1, (0.85-b)/0.10))
    movsd xmm4, [C_0_85]
    movsd xmm5, [rbp-128]
    subsd xmm4, xmm5
    movsd xmm5, [C_0_10]
    divsd xmm4, xmm5
    movsd [rbp-152], xmm4
    # clamp to [0,1]
    movsd xmm4, [rbp-152]
    movsd xmm5, [C_1_0]
    ucomisd xmm4, xmm5
    jbe .ale1
    movsd [rbp-152], xmm5
.ale1:
    movsd xmm4, [rbp-152]
    movsd xmm5, [C_0_0]
    ucomisd xmm4, xmm5
    jae .age0
    movsd [rbp-152], xmm5
.age0:
    # a is in [rbp-152]

    # g = 1
    movsd [rbp-160], [C_1_0]

    # Check u[c+1] < u[c]
    mov rax, r15
    add rax, 4
    imul rax, 56
    add rax, r11
    movsd xmm4, [rax+8]       # u[c+1]
    mov rax, r15
    add rax, 3
    imul rax, 56
    add rax, r11
    movsd xmm5, [rax+8]       # u[c]
    ucomisd xmm4, xmm5
    jae .fno
    # Update g
    # (0.75-z)/0.50
    movsd xmm4, [C_0_75]
    movsd xmm5, [rbp-144]
    subsd xmm4, xmm5
    movsd xmm5, [C_0_50]
    divsd xmm4, xmm5
    movsd [rbp-168], xmm4
    # clamp to [0,1]
    movsd xmm4, [rbp-168]
    movsd xmm5, [C_1_0]
    ucomisd xmm4, xmm5
    jbe .gle1
    movsd [rbp-168], xmm5
.gle1:
    movsd xmm4, [rbp-168]
    movsd xmm5, [C_0_0]
    ucomisd xmm4, xmm5
    jae .gge0
    movsd [rbp-168], xmm5
.gge0:
    # g = max(a, clamped)
    movsd xmm4, [rbp-152]
    movsd xmm5, [rbp-168]
    ucomisd xmm4, xmm5
    jae .maxok
    movsd xmm4, xmm5
.maxok:
    movsd [rbp-160], xmm4
.fno:
    # flat = min(1, g)
    movsd xmm4, [rbp-160]
    movsd xmm5, [C_1_0]
    ucomisd xmm4, xmm5
    jbe .fok
    movsd xmm4, xmm5
.fok:
    mov rax, r15
    add rax, 1
    movsd [rbp-2048+rax*8], xmm4

    inc r15
    mov rax, [rbp-8]
    cmp r15, rax
    jle .floop

    # Step 2: Compute left and right face states
    mov r15, -1
.sloop:
    # c = r15
    # For k=0..6
    mov r11, 0
.kloop:
    # k = r11
    # s0=q[7*(c+1)+k], s1=q[7*(c+2)+k], s2=q[7*(c+3)+k], s3=q[7*(c+4)+k], s4=q[7*(c+5)+k]
    mov rax, r15
    add rax, 1
    imul rax, 56
    add rax, r11
    imul rax, 8
    movsd xmm4, [r11+rax]
    movsd [rbp-176], xmm4    # s0

    mov rax, r15
    add rax, 2
    imul rax, 56
    add rax, r11
    imul rax, 8
    movsd xmm4, [r11+rax]
    movsd [rbp-184], xmm4    # s1

    mov rax, r15
    add rax, 3
    imul rax, 56
    add rax, r11
    imul rax, 8
    movsd xmm4, [r11+rax]
    movsd [rbp-192], xmm4    # s2

    mov rax, r15
    add rax, 4
    imul rax, 56
    add rax, r11
    imul rax, 8
    movsd xmm4, [r11+rax]
    movsd [rbp-200], xmm4    # s3

    mov rax, r15
    add rax, 5
    imul rax, 56
    add rax, r11
    imul rax, 8
    movsd xmm4, [r11+rax]
    movsd [rbp-208], xmm4    # s4

    # R1=(2*s0-7*s1+11*s2)/6
    movsd xmm4, [rbp-176]
    movsd xmm5, [C_2_0]
    mulsd xmm4, xmm5
    movsd xmm5, [rbp-184]
    movsd xmm6, [C_7_0]
    mulsd xmm5, xmm6
    subsd xmm4, xmm5
    movsd xmm5, [rbp-192]
    movsd xmm6, [C_11_0]
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    movsd xmm5, [C_6_0]
    divsd xmm4, xmm5
    movsd [rbp-216], xmm4    # R1

    # R2=(-s1+5*s2+2*s3)/6
    movsd xmm4, [rbp-184]
    movsd [rbp-224], xmm4    # temp for -s1
    # negate
    movsd xmm4, [rbp-224]
    # Use xor with sign
    # Just: 0 - s1
    movsd xmm5, [C_0_0]
    subsd xmm5, xmm4
    movsd [rbp-224], xmm5
    movsd xmm4, [rbp-192]
    movsd xmm6, [C_5_0]
    mulsd xmm4, xmm6
    addsd xmm5, xmm4
    movsd xmm4, [rbp-200]
    movsd xmm6, [C_2_0]
    mulsd xmm4, xmm6
    addsd xmm5, xmm4
    movsd xmm4, [C_6_0]
    divsd xmm5, xmm4
    movsd [rbp-232], xmm5    # R2

    # R3=(2*s2+5*s3-s4)/6
    movsd xmm4, [rbp-192]
    movsd xmm6, [C_2_0]
    mulsd xmm4, xmm6
    movsd xmm5, [rbp-200]
    movsd xmm7, [C_5_0]
    mulsd xmm5, xmm7
    addsd xmm4, xmm5
    movsd xmm5, [rbp-208]
    subsd xmm4, xmm5
    movsd xmm5, [C_6_0]
    divsd xmm4, xmm5
    movsd [rbp-240], xmm4    # R3

    # L1=(-s0+5*s1+2*s2)/6
    movsd xmm4, [rbp-176]
    movsd xmm5, [C_0_0]
    subsd xmm5, xmm4
    movsd xmm6, [rbp-184]
    movsd xmm7, [C_5_0]
    mulsd xmm6, xmm7
    addsd xmm5, xmm6
    movsd xmm6, [rbp-192]
    movsd xmm7, [C_2_0]
    mulsd xmm6, xmm7
    addsd xmm5, xmm6
    movsd xmm6, [C_6_0]
    divsd xmm5, xmm6
    movsd [rbp-248], xmm5    # L1

    # L2=(2*s1+5*s2-s3)/6
    movsd xmm4, [rbp-184]
    movsd xmm6, [C_2_0]
    mulsd xmm4, xmm6
    movsd xmm5, [rbp-192]
    movsd xmm7, [C_5_0]
    mulsd xmm5, xmm7
    addsd xmm4, xmm5
    movsd xmm5, [rbp-200]
    subsd xmm4, xmm5
    movsd xmm5, [C_6_0]
    divsd xmm4, xmm5
    movsd [rbp-256], xmm4    # L2

    # L3=(11*s2-7*s3+2*s4)/6
    movsd xmm4, [rbp-192]
    movsd xmm6, [C_11_0]
    mulsd xmm4, xmm6
    movsd xmm5, [rbp-200]
    movsd xmm7, [C_7_0]
    mulsd xmm5, xmm7
    subsd xmm4, xmm5
    movsd xmm5, [rbp-208]
    movsd xmm7, [C_2_0]
    mulsd xmm5, xmm7
    addsd xmm4, xmm5
    movsd xmm5, [C_6_0]
    divsd xmm4, xmm5
    movsd [rbp-264], xmm4    # L3

    # b1=13/12*(s0-2*s1+s2)^2+0.25*(s0-4*s1+3*s2)^2
    # s0-2*s1+s2
    movsd xmm4, [rbp-176]
    movsd xmm5, [rbp-184]
    movsd xmm6, [C_2_0]
    mulsd xmm5, xmm6
    subsd xmm4, xmm5
    movsd xmm5, [rbp-192]
    addsd xmm4, xmm5
    movsd [rbp-272], xmm4
    # square
    movsd xmm4, [rbp-272]
    mulsd xmm4, [rbp-272]
    movsd [rbp-280], xmm4
    # *13/12
    movsd xmm4, [rbp-280]
    movsd xmm5, [C_13_12]
    mulsd xmm4, xmm5
    movsd [rbp-288], xmm4

    # s0-4*s1+3*s2
    movsd xmm4, [rbp-176]
    movsd xmm5, [rbp-184]
    movsd xmm6, [C_4_0]
    mulsd xmm5, xmm6
    subsd xmm4, xmm5
    movsd xmm5, [rbp-192]
    movsd xmm6, [C_3_0]
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    movsd [rbp-296], xmm4
    movsd xmm4, [rbp-296]
    mulsd xmm4, [rbp-296]
    movsd [rbp-304], xmm4
    movsd xmm4, [rbp-304]
    movsd xmm5, [C_0_25]
    mulsd xmm4, xmm5
    addsd xmm4, [rbp-288]
    movsd [rbp-312], xmm4    # b1

    # b2=13/12*(s1-2*s2+s3)^2+0.25*(s1-s3)^2
    movsd xmm4, [rbp-184]
    movsd xmm5, [rbp-192]
    movsd xmm6, [C_2_0]
    mulsd xmm5, xmm6
    subsd xmm4, xmm5
    movsd xmm5, [rbp-200]
    addsd xmm4, xmm5
    movsd [rbp-320], xmm4
    movsd xmm4, [rbp-320]
    mulsd xmm4, [rbp-320]
    movsd [rbp-328], xmm4
    movsd xmm4, [rbp-328]
    movsd xmm5, [C_13_12]
    mulsd xmm4, xmm5
    movsd [rbp-336], xmm4

    movsd xmm4, [rbp-184]
    movsd xmm5, [rbp-200]
    subsd xmm4, xmm5
    movsd [rbp-344], xmm4
    movsd xmm4, [rbp-344]
    mulsd xmm4, [rbp-344]
    movsd [rbp-352], xmm4
    movsd xmm4, [rbp-352]
    movsd xmm5, [C_0_25]
    mulsd xmm4, xmm5
    addsd xmm4, [rbp-336]
    movsd [rbp-360], xmm4    # b2

    # b3=13/12*(s2-2*s3+s4)^2+0.25*(3*s2-4*s3+s4)^2
    movsd xmm4, [rbp-192]
    movsd xmm5, [rbp-200]
    movsd xmm6, [C_2_0]
    mulsd xmm5, xmm6
    subsd xmm4, xmm5
    movsd xmm5, [rbp-208]
    addsd xmm4, xmm5
    movsd [rbp-368], xmm4
    movsd xmm4, [rbp-368]
    mulsd xmm4, [rbp-368]
    movsd [rbp-376], xmm4
    movsd xmm4, [rbp-376]
    movsd xmm5, [C_13_12]
    mulsd xmm4, xmm5
    movsd [rbp-384], xmm4

    movsd xmm4, [rbp-192]
    movsd xmm6, [C_3_0]
    mulsd xmm4, xmm6
    movsd xmm5, [rbp-200]
    movsd xmm7, [C_4_0]
    mulsd xmm5, xmm7
    subsd xmm4, xmm5
    movsd xmm5, [rbp-208]
    addsd xmm4, xmm5
    movsd [rbp-392], xmm4
    movsd xmm4, [rbp-392]
    mulsd xmm4, [rbp-392]
    movsd [rbp-400], xmm4
    movsd xmm4, [rbp-400]
    movsd xmm5, [C_0_25]
    mulsd xmm4, xmm5
    addsd xmm4, [rbp-384]
    movsd [rbp-408], xmm4    # b3

    # tau=|b1-b3|
    movsd xmm4, [rbp-312]
    movsd xmm5, [rbp-408]
    subsd xmm4, xmm5
    mulsd xmm4, xmm4
    sqrtsd xmm4, xmm4
    movsd [rbp-416], xmm4    # tau

    # ck for k=1,2,3: 1+tau/(bk+1e-36)
    # For k=0, no smoothing (ck=1 effectively, but we handle k=0 separately)
    # Actually the problem says "for k=1,2,3", so k=0 has no smoothing

    # Right weights: wk = (0.1,0.6,0.3)k * ck, then normalize
    # For k=0: w1=0.1, w2=0.6, w3=0.3 (no ck)
    # For k>0: w1=0.1*ck1, w2=0.6*ck2, w3=0.3*ck3

    # Compute ck1, ck2, ck3
    movsd xmm4, [C_e36]
    addsd xmm4, [rbp-312]    # b1+1e-36
    movsd xmm5, [rbp-416]
    divsd xmm5, xmm4
    addsd xmm5, [C_1_0]
    movsd [rbp-424], xmm5    # ck1

    movsd xmm4, [C_e36]
    addsd xmm4, [rbp-360]    # b2+1e-36
    movsd xmm5, [rbp-416]
    divsd xmm5, xmm4
    addsd xmm5, [C_1_0]
    movsd [rbp-432], xmm5    # ck2

    movsd xmm4, [C_e36]
    addsd xmm4, [rbp-408]    # b3+1e-36
    movsd xmm5, [rbp-416]
    divsd xmm5, xmm4
    addsd xmm5, [C_1_0]
    movsd [rbp-440], xmm5    # ck3

    # Right weights
    movsd xmm4, [C_0_1]
    mulsd xmm4, [rbp-424]
    movsd [rbp-448], xmm4    # wr1
    movsd xmm4, [C_0_6]
    mulsd xmm4, [rbp-432]
    movsd [rbp-456], xmm4    # wr2
    movsd xmm4, [C_0_3]
    mulsd xmm4, [rbp-440]
    movsd [rbp-464], xmm4    # wr3

    addsd xmm4, [rbp-456]
    addsd xmm4, [rbp-464]
    movsd [rbp-472], xmm4    # sum_wr
    movsd xmm4, [rbp-448]
    divsd xmm4, [rbp-472]
    movsd [rbp-480], xmm4
    movsd xmm4, [rbp-456]
    divsd xmm4, [rbp-472]
    movsd [rbp-488], xmm4
    movsd xmm4, [rbp-464]
    divsd xmm4, [rbp-472]
    movsd [rbp-496], xmm4

    # r = wr1*R1+wr2*R2+wr3*R3
    movsd xmm4, [rbp-480]
    mulsd xmm4, [rbp-216]
    movsd [rbp-504], xmm4
    movsd xmm4, [rbp-488]
    mulsd xmm4, [rbp-232]
    addsd xmm4, [rbp-504]
    movsd [rbp-504], xmm4
    movsd xmm4, [rbp-496]
    mulsd xmm4, [rbp-240]
    addsd xmm4, [rbp-504]
    movsd [rbp-512], xmm4    # r_raw

    # Left weights
    movsd xmm4, [C_0_3]
    mulsd xmm4, [rbp-424]
    movsd [rbp-520], xmm4
    movsd xmm4, [C_0_6]
    mulsd xmm4, [rbp-432]
    movsd [rbp-528], xmm4
    movsd xmm4, [C_0_1]
    mulsd xmm4, [rbp-440]
    movsd [rbp-536], xmm4

    addsd xmm4, [rbp-528]
    addsd xmm4, [rbp-536]
    movsd [rbp-544], xmm4
    movsd xmm4, [rbp-520]
    divsd xmm4, [rbp-544]
    movsd [rbp-552], xmm4
    movsd xmm4, [rbp-528]
    divsd xmm4, [rbp-544]
    movsd [rbp-560], xmm4
    movsd xmm4, [rbp-536]
    divsd xmm4, [rbp-544]
    movsd [rbp-568], xmm4

    # l = wl1*L1+wl2*L2+wl3*L3
    movsd xmm4, [rbp-552]
    mulsd xmm4, [rbp-248]
    movsd [rbp-576], xmm4
    movsd xmm4, [rbp-560]
    mulsd xmm4, [rbp-256]
    addsd xmm4, [rbp-576]
    movsd [rbp-576], xmm4
    movsd xmm4, [rbp-568]
    mulsd xmm4, [rbp-264]
    addsd xmm4, [rbp-576]
    movsd [rbp-584], xmm4    # l_raw

    # Apply flattening
    mov rax, r15
    add rax, 1
    movsd xmm4, [rbp-2048+rax*8]   # flat[c]
    movsd [rbp-592], xmm4

    # l = flat*l_raw+(1-flat)*s2
    movsd xmm4, [rbp-592]
    mulsd xmm4, [rbp-584]
    movsd [rbp-600], xmm4
    movsd xmm4, [C_1_0]
    movsd xmm5, [rbp-592]
    subsd xmm4, xmm5
    mulsd xmm4, [rbp-192]
    addsd xmm4, [rbp-600]
    movsd [rbp-608], xmm4    # l_final

    # r = flat*r_raw+(1-flat)*s2
    movsd xmm4, [rbp-592]
    mulsd xmm4, [rbp-512]
    movsd [rbp-616], xmm4
    movsd xmm4, [C_1_0]
    movsd xmm5, [rbp-592]
    subsd xmm4, xmm5
    mulsd xmm4, [rbp-192]
    addsd xmm4, [rbp-616]
    movsd [rbp-624], xmm4    # r_final

    # Check (r-s2)*(s2-l)<=0
    movsd xmm4, [rbp-624]
    movsd xmm5, [rbp-192]
    subsd xmm4, xmm5
    movsd [rbp-632], xmm4
    movsd xmm4, [rbp-192]
    movsd xmm5, [rbp-608]
    subsd xmm4, xmm5
    mulsd xmm4, [rbp-632]
    movsd [rbp-640], xmm4
    # Check <=0
    movsd xmm4, [rbp-640]
    movsd xmm5, [C_0_0]
    ucomisd xmm4, xmm5
    ja .noreset
    movsd [rbp-608], [rbp-192]
    movsd [rbp-624], [rbp-192]
.noreset:

    # Store left[c][k] and right[c][k]
    mov rax, r15
    add rax, 1
    mov r11, r11
    # left at rbp-4096 + (c+1)*56 + k*8
    mov r12, r15
    add r12, 1
    imul r12, 56
    add r12, r11
    imul r12, 8
    movsd [rbp-4096+r12], [rbp-608]
    movsd [rbp-6144+r12], [rbp-624]

    inc r11
    cmp r11, 6
    jle .kloop
    # Apply density/pressure floors
    # For c, k=0 (rho) and k=4 (p)
    mov r12, r15
    add r12, 1
    imul r12, 56
    # left[c][0] = max(left[c][0], smalldens)
    movsd xmm4, [rbp-4096+r12]
    movsd xmm5, [rbp-56]   # smalldens
    ucomisd xmm4, xmm5
    jae .ldok
    movsd [rbp-4096+r12], xmm5
.ldok:
    # left[c][4] = max(left[c][4], smallpres)
    lea r11, [r12+32]
    movsd xmm4, [rbp-4096+r11]
    movsd xmm5, [rbp-64]   # smallpres
    ucomisd xmm4, xmm5
    jae .lpok
    movsd [rbp-4096+r11], xmm5
.lpok:
    # right similarly
    movsd xmm4, [rbp-6144+r12]
    movsd xmm5, [rbp-56]
    ucomisd xmm4, xmm5
    jae .rdok
    movsd [rbp-6144+r12], xmm5
.rdok:
    lea r11, [r12+32]
    movsd xmm4, [rbp-6144+r11]
    movsd xmm5, [rbp-64]
    ucomisd xmm4, xmm5
    jae .rpok
    movsd [rbp-6144+r11], xmm5
.rpok:

    inc r15
    mov rax, [rbp-8]
    cmp r15, rax
    jle .sloop

    # Step 3+4: Compute flux for each face f=0..n
    mov r15, 0
.fluxloop:
    # f = r15
    # L = right[f-1], R = left[f]
    # right[f-1] at rbp-6144 + f*56 + k*8
    # left[f] at rbp-4096 + (f+1)*56 + k*8

    # Check min(rho_L,rho_R,p_L,p_R) < tiny
    mov r11, r15
    imul r11, 56
    movsd xmm4, [rbp-6144+r11]      # rho_L
    movsd [rbp-656], xmm4
    add r11, 32
    movsd xmm4, [rbp-6144+r11]      # p_L
    movsd [rbp-664], xmm4

    mov r11, r15
    add r11, 1
    imul r11, 56
    movsd xmm4, [rbp-4096+r11]      # rho_R
    movsd [rbp-672], xmm4
    add r11, 32
    movsd xmm4, [rbp-4096+r11]      # p_R
    movsd [rbp-680], xmm4

    # Check if any < tiny
    movsd xmm4, [rbp-48]   # tiny
    movsd xmm5, [rbp-656]
    ucomisd xmm5, xmm4
    jae .not_tiny1
    jmp .zero_flux
.not_tiny1:
    movsd xmm5, [rbp-672]
    ucomisd xmm5, xmm4
    jae .not_tiny2
    jmp .zero_flux
.not_tiny2:
    movsd xmm5, [rbp-664]
    ucomisd xmm5, xmm4
    jae .not_tiny3
    jmp .zero_flux
.not_tiny3:
    movsd xmm5, [rbp-680]
    ucomisd xmm5, xmm4
    jae .not_tiny4
    jmp .zero_flux
.not_tiny4:

    # Compute Riemann flux
    # Load all L and R values
    # L: rho,u,v,w,p,gamma,re at rbp-6144+f*56+k*8
    # R: rho,u,v,w,p,gamma,re at rbp-4096+(f+1)*56+k*8
    mov r11, r15
    imul r11, 56
    mov r12, r15
    add r12, 1
    imul r12, 56

    movsd [rbp-704], [rbp-6144+r11]       # rho_L
    movsd [rbp-712], [rbp-6144+r11+8]     # u_L
    movsd [rbp-720], [rbp-6144+r11+16]    # v_L
    movsd [rbp-728], [rbp-6144+r11+24]    # w_L
    movsd [rbp-736], [rbp-6144+r11+32]    # p_L
    movsd [rbp-744], [rbp-6144+r11+40]    # gamma_L
    movsd [rbp-752], [rbp-6144+r11+48]    # re_L

    movsd [rbp-760], [rbp-4096+r12]       # rho_R
    movsd [rbp-768], [rbp-4096+r12+8]     # u_R
    movsd [rbp-776], [rbp-4096+r12+16]    # v_R
    movsd [rbp-784], [rbp-4096+r12+24]    # w_R
    movsd [rbp-792], [rbp-4096+r12+32]    # p_R
    movsd [rbp-800], [rbp-4096+r12+40]    # gamma_R
    movsd [rbp-808], [rbp-4096+r12+48]    # re_R

    # c_L = sqrt(gamma_L*p_L/rho_L)
    movsd xmm4, [rbp-744]
    mulsd xmm4, [rbp-736]
    divsd xmm4, [rbp-704]
    sqrtsd xmm4, xmm4
    movsd [rbp-816], xmm4    # c_L

    movsd xmm4, [rbp-800]
    mulsd xmm4, [rbp-792]
    divsd xmm4, [rbp-760]
    sqrtsd xmm4, xmm4
    movsd [rbp-824], xmm4    # c_R

    # SL = min(u_L-c_L, u_R-c_R)
    movsd xmm4, [rbp-712]
    subsd xmm4, [rbp-816]
    movsd [rbp-832], xmm4
    movsd xmm4, [rbp-768]
    subsd xmm4, [rbp-824]
    ucomisd xmm4, [rbp-832]
    jbe .sl_set
    movsd [rbp-832], xmm4
.sl_set:

    # SR = max(u_L+c_L, u_R+c_R)
    movsd xmm4, [rbp-712]
    addsd xmm4, [rbp-816]
    movsd [rbp-840], xmm4
    movsd xmm4, [rbp-768]
    addsd xmm4, [rbp-824]
    ucomisd xmm4, [rbp-840]
    jae .sr_set
    movsd [rbp-840], xmm4
.sr_set:

    # U_L and U_R
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, 0.5*rho_L*(u^2+v^2+w^2)+re_L)
    movsd xmm4, [rbp-704]
    movsd [rbp-848], xmm4    # U_L[0]
    movsd xmm4, [rbp-704]
    mulsd xmm4, [rbp-712]
    movsd [rbp-856], xmm4    # U_L[1]
    movsd xmm4, [rbp-704]
    mulsd xmm4, [rbp-720]
    movsd [rbp-864], xmm4    # U_L[2]
    movsd xmm4, [rbp-704]
    mulsd xmm4, [rbp-728]
    movsd [rbp-872], xmm4    # U_L[3]
    # 0.5*rho_L*(u^2+v^2+w^2)+re_L
    movsd xmm4, [rbp-712]
    mulsd xmm4, [rbp-712]
    movsd [rbp-880], xmm4
    movsd xmm4, [rbp-720]
    mulsd xmm4, [rbp-720]
    addsd xmm4, [rbp-880]
    movsd [rbp-880], xmm4
    movsd xmm4, [rbp-728]
    mulsd xmm4, [rbp-728]
    addsd xmm4, [rbp-880]
    movsd xmm4, [rbp-704]
    mulsd xmm4, [rbp-880]
    movsd xmm5, [C_0_5]
    mulsd xmm4, xmm5
    addsd xmm4, [rbp-752]
    movsd [rbp-888], xmm4    # U_L[4]

    movsd xmm4, [rbp-760]
    movsd [rbp-896], xmm4
    movsd xmm4, [rbp-760]
    mulsd xmm4, [rbp-768]
    movsd [rbp-904], xmm4
    movsd xmm4, [rbp-760]
    mulsd xmm4, [rbp-776]
    movsd [rbp-912], xmm4
    movsd xmm4, [rbp-760]
    mulsd xmm4, [rbp-784]
    movsd [rbp-920], xmm4
    movsd xmm4, [rbp-768]
    mulsd xmm4, [rbp-768]
    movsd [rbp-928], xmm4
    movsd xmm4, [rbp-776]
    mulsd xmm4, [rbp-776]
    addsd xmm4, [rbp-928]
    movsd [rbp-928], xmm4
    movsd xmm4, [rbp-784]
    mulsd xmm4, [rbp-784]
    addsd xmm4, [rbp-928]
    movsd xmm4, [rbp-760]
    mulsd xmm4, [rbp-928]
    movsd xmm5, [C_0_5]
    mulsd xmm4, xmm5
    addsd xmm4, [rbp-808]
    movsd [rbp-936], xmm4    # U_R[4]

    # F_L
    movsd xmm4, [rbp-856]
    mulsd xmm4, [rbp-712]
    addsd xmm4, [rbp-736]
    movsd [rbp-944], xmm4    # F_L[1]
    movsd [rbp-936], [rbp-848]  # copy U_L[4] to temp
    movsd xmm4, [rbp-936]
    addsd xmm4, [rbp-736]
    mulsd xmm4, [rbp-712]
    movsd [rbp-952], xmm4    # F_L[4]
    # F_L[0]=U_L[0]*u_L, F_L[2]=U_L[2]*u_L, F_L[3]=U_L[3]*u_L
    movsd xmm4, [rbp-848]
    mulsd xmm4, [rbp-712]
    movsd [rbp-960], xmm4
    movsd xmm4, [rbp-864]
    mulsd xmm4, [rbp-712]
    movsd [rbp-968], xmm4
    movsd xmm4, [rbp-872]
    mulsd xmm4, [rbp-712]
    movsd [rbp-976], xmm4

    # F_R
    movsd xmm4, [rbp-904]
    mulsd xmm4, [rbp-768]
    addsd xmm4, [rbp-792]
    movsd [rbp-984], xmm4
    movsd xmm4, [rbp-936]
    addsd xmm4, [rbp-792]
    mulsd xmm4, [rbp-768]
    movsd [rbp-992], xmm4
    movsd xmm4, [rbp-896]
    mulsd xmm4, [rbp-768]
    movsd [rbp-1000], xmm4
    movsd xmm4, [rbp-912]
    mulsd xmm4, [rbp-768]
    movsd [rbp-1008], xmm4
    movsd xmm4, [rbp-920]
    mulsd xmm4, [rbp-768]
    movsd [rbp-1016], xmm4

    # Check hybrid and shock
    test r14, r14
    je .no_hybrid
    mov rax, r15
    mov rax, [r12+rax*8]      # shock[f]
    test rax, rax
    jne .hybrid_active
    dec r15
    mov rax, [r12+rax*8]      # shock[f-1]
    inc r15
    test rax, rax
    jne .hybrid_active
.no_hybrid:
    # Standard HLL
    movsd xmm4, [rbp-832]
    movsd xmm5, [C_0_0]
    ucomisd xmm4, xmm5
    jae .sl_ge0
    movsd xmm4, [rbp-840]
    ucomisd xmm4, xmm5
    jge .sr_ge0
    # SR < 0
    movsd [rbp-1024], [rbp-1000]
    movsd [rbp-1032], [rbp-1008]
    movsd [rbp-1040], [rbp-1016]
    movsd [rbp-1048], [rbp-984]
    movsd [rbp-1056], [rbp-992]
    jmp .add_visc
.sl_ge0:
    # SL >= 0
    movsd [rbp-1024], [rbp-960]
    movsd [rbp-1032], [rbp-968]
    movsd [rbp-1040], [rbp-976]
    movsd [rbp-1048], [rbp-944]
    movsd [rbp-1056], [rbp-952]
    jmp .add_visc
.sr_ge0:
    # 0 < SL < SR
    # qs = (rm*u_R - lm*u_L + p_L - p_R)/(rm-lm)
    # lm = rho_L*(SL-u_L), rm = rho_R*(SR-u_R)
    movsd xmm4, [rbp-832]
    movsd xmm5, [rbp-712]
    subsd xmm4, xmm5
    movsd xmm5, [rbp-704]
    mulsd xmm4, xmm5
    movsd [rbp-1064], xmm4    # lm
    movsd xmm4, [rbp-840]
    movsd xmm5, [rbp-768]
    subsd xmm4, xmm5
    movsd xmm5, [rbp-760]
    mulsd xmm4, xmm5
    movsd [rbp-1072], xmm4    # rm
    movsd xmm4, [rbp-1072]
    mulsd xmm4, [rbp-768]
    movsd [rbp-1080], xmm4
    movsd xmm4, [rbp-1064]
    mulsd xmm4, [rbp-712]
    subsd xmm4, [rbp-1080]
    movsd xmm5, [rbp-736]
    movsd xmm6, [rbp-792]
    subsd xmm5, xmm6
    addsd xmm4, xmm5
    movsd [rbp-1088], xmm4
    movsd xmm4, [rbp-1072]
    movsd xmm5, [rbp-1064]
    subsd xmm4, xmm5
    divsd xmm4, [rbp-1088]
    movsd [rbp-1096], xmm4    # qs
    movsd xmm4, [rbp-1064]
    movsd xmm5, [rbp-1096]
    movsd xmm6, [rbp-712]
    subsd xmm5, xmm6
    mulsd xmm4, xmm5
    addsd xmm4, [rbp-736]
    movsd [rbp-1104], xmm4    # ps
    # Check qs >= 0
    movsd xmm4, [rbp-1096]
    movsd xmm5, [C_0_0]
    ucomisd xmm4, xmm5
    jae .qs_ge0
    # K=R, S=SR
    movsd [rbp-1112], [rbp-840]
    movsd [rbp-1120], [rbp-760]
    movsd [rbp-1128], [rbp-768]
    movsd [rbp-1136], [rbp-776]
    movsd [rbp-1144], [rbp-784]
    movsd [rbp-1152], [rbp-792]
    movsd [rbp-1160], [rbp-936]
    movsd [rbp-1168], [rbp-808]
    movsd [rbp-1176], [rbp-904]
    movsd [rbp-1184], [rbp-912]
    movsd [rbp-1192], [rbp-920]
    movsd [rbp-1200], [rbp-944]
    movsd [rbp-1208], [rbp-952]
    movsd [rbp-1216], [rbp-1000]
    movsd [rbp-1224], [rbp-1008]
    movsd [rbp-1232], [rbp-1016]
    movsd [rbp-1240], [rbp-984]
    movsd [rbp-1248], [rbp-992]
    movsd [rbp-1256], [rbp-1072]
    movsd [rbp-1264], [rbp-1104]
    jmp .compute_us
.qs_ge0:
    # K=L, S=SL
    movsd [rbp-1112], [rbp-832]
    movsd [rbp-1120], [rbp-704]
    movsd [rbp-1128], [rbp-712]
    movsd [rbp-1136], [rbp-720]
    movsd [rbp-1144], [rbp-728]
    movsd [rbp-1152], [rbp-736]
    movsd [rbp-1160], [rbp-848]
    movsd [rbp-1168], [rbp-752]
    movsd [rbp-1176], [rbp-856]
    movsd [rbp-1184], [rbp-864]
    movsd [rbp-1192], [rbp-872]
    movsd [rbp-1200], [rbp-960]
    movsd [rbp-1208], [rbp-952]
    movsd [rbp-1216], [rbp-968]
    movsd [rbp-1224], [rbp-976]
    movsd [rbp-1232], [rbp-944]
    movsd [rbp-1240], [rbp-944]
    movsd [rbp-1248], [rbp-952]
    movsd [rbp-1256], [rbp-1064]
    movsd [rbp-1264], [rbp-1104]
.compute_us:
    # nk = S-u_K, dk = S-qs
    movsd xmm4, [rbp-1112]
    movsd xmm5, [rbp-1128]
    subsd xmm4, xmm5
    movsd [rbp-1272], xmm4    # nk
    movsd xmm4, [rbp-1112]
    movsd xmm5, [rbp-1096]
    subsd xmm4, xmm5
    movsd [rbp-1280], xmm4    # dk
    # Us[0] = rho_K*nk/dk
    movsd xmm4, [rbp-1120]
    mulsd xmm4, [rbp-1272]
    divsd xmm4, [rbp-1280]
    movsd [rbp-1288], xmm4
    # Us[1] = Us[0]*qs
    movsd xmm4, [rbp-1288]
    mulsd xmm4, [rbp-1096]
    movsd [rbp-1296], xmm4
    # Us[2] = U_K[2]*nk/dk
    movsd xmm4, [rbp-1184]
    mulsd xmm4, [rbp-1272]
    divsd xmm4, [rbp-1280]
    movsd [rbp-1304], xmm4
    # Us[3] = U_K[3]*nk/dk
    movsd xmm4, [rbp-1192]
    mulsd xmm4, [rbp-1272]
    divsd xmm4, [rbp-1280]
    movsd [rbp-1312], xmm4
    # Us[4] = (U_K[4]*nk+ps*qs-p_K*u_K)/dk
    movsd xmm4, [rbp-1160]
    mulsd xmm4, [rbp-1272]
    movsd [rbp-1320], xmm4
    movsd xmm4, [rbp-1264]
    mulsd xmm4, [rbp-1096]
    addsd xmm4, [rbp-1320]
    movsd xmm5, [rbp-1152]
    movsd xmm6, [rbp-1128]
    mulsd xmm5, xmm6
    subsd xmm4, xmm5
    divsd xmm4, [rbp-1280]
    movsd [rbp-1328], xmm4
    # F = F_K + S*(Us-U_K)
    # For each component
    movsd xmm4, [rbp-1288]
    movsd xmm5, [rbp-1120]
    subsd xmm4, xmm5
    movsd [rbp-1336], xmm4
    movsd xmm4, [rbp-1112]
    mulsd xmm4, [rbp-1336]
    addsd xmm4, [rbp-1200]
    movsd [rbp-1344], xmm4

    movsd xmm4, [rbp-1296]
    movsd xmm5, [rbp-1176]
    subsd xmm4, xmm5
    movsd [rbp-1336], xmm4
    movsd xmm4, [rbp-1112]
    mulsd xmm4, [rbp-1336]
    addsd xmm4, [rbp-1208]
    movsd [rbp-1352], xmm4

    movsd xmm4, [rbp-1304]
    movsd xmm5, [rbp-1184]
    subsd xmm4, xmm5
    movsd [rbp-1336], xmm4
    movsd xmm4, [rbp-1112]
    mulsd xmm4, [rbp-1336]
    addsd xmm4, [rbp-1216]
    movsd [rbp-1360], xmm4

    movsd xmm4, [rbp-1312]
    movsd xmm5, [rbp-1192]
    subsd xmm4, xmm5
    movsd [rbp-1336], xmm4
    movsd xmm4, [rbp-1112]
    mulsd xmm4, [rbp-1336]
    addsd xmm4, [rbp-1224]
    movsd [rbp-1368], xmm4

    movsd xmm4, [rbp-1328]
    movsd xmm5, [rbp-1160]
    subsd xmm4, xmm5
    movsd [rbp-1336], xmm4
    movsd xmm4, [rbp-1112]
    mulsd xmm4, [rbp-1336]
    addsd xmm4, [rbp-1248]
    movsd [rbp-1376], xmm4

    movsd [rbp-1024], [rbp-1344]
    movsd [rbp-1032], [rbp-1352]
    movsd [rbp-1040], [rbp-1360]
    movsd [rbp-1048], [rbp-1368]
    movsd [rbp-1056], [rbp-1376]
    jmp .add_visc

.hybrid_active:
    # Hybrid HLLC
    movsd xmm4, [rbp-832]
    movsd xmm5, [C_0_0]
    ucomisd xmm4, xmm5
    jae .h_sl_ge0
    movsd xmm4, [rbp-840]
    ucomisd xmm4, xmm5
    jge .h_sr_ge0
    movsd [rbp-1024], [rbp-1000]
    movsd [rbp-1032], [rbp-1008]
    movsd [rbp-1040], [rbp-1016]
    movsd [rbp-1048], [rbp-984]
    movsd [rbp-1056], [rbp-992]
    jmp .add_visc
.h_sl_ge0:
    movsd [rbp-1024], [rbp-960]
    movsd [rbp-1032], [rbp-968]
    movsd [rbp-1040], [rbp-976]
    movsd [rbp-1048], [rbp-944]
    movsd [rbp-1056], [rbp-952]
    jmp .add_visc
.h_sr_ge0:
    # F = (SR*F_L-SL*F_R+SR*SL*(U_R-U_L))/(SR-SL)
    # For each component
    movsd xmm4, [rbp-840]
    movsd xmm5, [rbp-832]
    subsd xmm4, xmm5
    movsd [rbp-1384], xmm4    # SR-SL
    # Component 0
    movsd xmm4, [rbp-840]
    mulsd xmm4, [rbp-960]
    movsd [rbp-1392], xmm4
    movsd xmm4, [rbp-832]
    mulsd xmm4, [rbp-1000]
    subsd xmm4, [rbp-1392]
    movsd xmm5, [rbp-840]
    movsd xmm6, [rbp-832]
    mulsd xmm5, xmm6
    movsd xmm6, [rbp-896]
    movsd xmm7, [rbp-848]
    subsd xmm6, xmm7
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    divsd xmm4, [rbp-1384]
    movsd [rbp-1024], xmm4
    # Component 1
    movsd xmm4, [rbp-840]
    mulsd xmm4, [rbp-944]
    movsd [rbp-1392], xmm4
    movsd xmm4, [rbp-832]
    mulsd xmm4, [rbp-984]
    subsd xmm4, [rbp-1392]
    movsd xmm5, [rbp-840]
    movsd xmm6, [rbp-832]
    mulsd xmm5, xmm6
    movsd xmm6, [rbp-904]
    movsd xmm7, [rbp-856]
    subsd xmm6, xmm7
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    divsd xmm4, [rbp-1384]
    movsd [rbp-1048], xmm4
    # Component 2
    movsd xmm4, [rbp-840]
    mulsd xmm4, [rbp-968]
    movsd [rbp-1392], xmm4
    movsd xmm4, [rbp-832]
    mulsd xmm4, [rbp-1008]
    subsd xmm4, [rbp-1392]
    movsd xmm5, [rbp-840]
    movsd xmm6, [rbp-832]
    mulsd xmm5, xmm6
    movsd xmm6, [rbp-912]
    movsd xmm7, [rbp-864]
    subsd xmm6, xmm7
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    divsd xmm4, [rbp-1384]
    movsd [rbp-1032], xmm4
    # Component 3
    movsd xmm4, [rbp-840]
    mulsd xmm4, [rbp-976]
    movsd [rbp-1392], xmm4
    movsd xmm4, [rbp-832]
    mulsd xmm4, [rbp-1016]
    subsd xmm4, [rbp-1392]
    movsd xmm5, [rbp-840]
    movsd xmm6, [rbp-832]
    mulsd xmm5, xmm6
    movsd xmm6, [rbp-920]
    movsd xmm7, [rbp-872]
    subsd xmm6, xmm7
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    divsd xmm4, [rbp-1384]
    movsd [rbp-1040], xmm4
    # Component 4
    movsd xmm4, [rbp-840]
    mulsd xmm4, [rbp-952]
    movsd [rbp-1392], xmm4
    movsd xmm4, [rbp-832]
    mulsd xmm4, [rbp-992]
    subsd xmm4, [rbp-1392]
    movsd xmm5, [rbp-840]
    movsd xmm6, [rbp-832]
    mulsd xmm5, xmm6
    movsd xmm6, [rbp-936]
    movsd xmm7, [rbp-888]
    subsd xmm6, xmm7
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    divsd xmm4, [rbp-1384]
    movsd [rbp-1056], xmm4
    jmp .add_visc

.zero_flux:
    movsd [rbp-1024], [C_0_0]
    movsd [rbp-1032], [C_0_0]
    movsd [rbp-1040], [C_0_0]
    movsd [rbp-1048], [C_0_0]
    movsd [rbp-1056], [C_0_0]

.add_visc:
    # Check cvisc != 0
    movsd xmm4, [rbp-72]
    movsd xmm5, [C_0_0]
    ucomisd xmm4, xmm5
    ucomisd xmm5, xmm4
    jp .no_visc    # NaN check
    jae .no_visc
    # cvisc > 0
    # nu = cvisc*max(u_A-u_B,0) where A=cell f-1, B=cell f
    # u_A = q[7*(f+2)+1], u_B = q[7*(f+3)+1]
    mov rax, r15
    add rax, 2
    imul rax, 56
    add rax, r11
    movsd xmm4, [rax+8]
    mov rax, r15
    add rax, 3
    imul rax, 56
    add rax, r11
    movsd xmm5, [rax+8]
    subsd xmm4, xmm5
    movsd xmm5, [C_0_0]
    ucomisd xmm4, xmm5
    jae .nu_pos
    movsd xmm4, xmm5
.nu_pos:
    movsd xmm5, [rbp-72]
    mulsd xmm4, xmm5
    movsd [rbp-1400], xmm4    # nu
    # C_A and C_B
    # C_A = (rho_A, rho_A*u_A, rho_A*v_A, rho_A*w_A, 0.5*rho_A*(u^2+v^2+w^2)+re_A)
    # rho_A=q[7*(f+2)+0], etc.
    mov rax, r15
    add rax, 2
    imul rax, 56
    add rax, r11
    movsd [rbp-1408], [rax]
    movsd xmm4, [rbp-1408]
    mov rax, r15
    add rax, 2
    imul rax, 56
    add rax, r11
    movsd xmm4, [rax+8]
    mulsd xmm4, [rbp-1408]
    movsd [rbp-1416], xmm4
    mov rax, r15
    add rax, 2
    imul rax, 56
    add rax, r11
    movsd xmm4, [rax+16]
    mulsd xmm4, [rbp-1408]
    movsd [rbp-1424], xmm4
    mov rax, r15
    add rax, 2
    imul rax, 56
    add rax, r11
    movsd xmm4, [rax+24]
    mulsd xmm4, [rbp-1408]
    movsd [rbp-1432], xmm4
    mov rax, r15
    add rax, 2
    imul rax, 56
    add rax, r11
    movsd xmm4, [rax+8]
    mulsd xmm4, [rax+8]
    mov rax, r15
    add rax, 2
    imul rax, 56
    add rax, r11
    movsd xmm5, [rax+16]
    mulsd xmm5, [rax+16]
    addsd xmm4, xmm5
    mov rax, r15
    add rax, 2
    imul rax, 56
    add rax, r11
    movsd xmm5, [rax+24]
    mulsd xmm5, [rax+24]
    addsd xmm4, xmm5
    mulsd xmm4, [rbp-1408]
    movsd xmm5, [C_0_5]
    mulsd xmm4, xmm5
    mov rax, r15
    add rax, 2
    imul rax, 56
    add rax, r11
    addsd xmm4, [rax+48]
    movsd [rbp-1440], xmm4

    # C_B
    mov rax, r15
    add rax, 3
    imul rax, 56
    add rax, r11
    movsd [rbp-1448], [rax]
    mov rax, r15
    add rax, 3
    imul rax, 56
    add rax, r11
    movsd xmm4, [rax+8]
    mulsd xmm4, [rbp-1448]
    movsd [rbp-1456], xmm4
    mov rax, r15
    add rax, 3
    imul rax, 56
    add rax, r11
    movsd xmm4, [rax+16]
    mulsd xmm4, [rbp-1448]
    movsd [rbp-1464], xmm4
    mov rax, r15
    add rax, 3
    imul rax, 56
    add rax, r11
    movsd xmm4, [rax+24]
    mulsd xmm4, [rbp-1448]
    movsd [rbp-1472], xmm4
    mov rax, r15
    add rax, 3
    imul rax, 56
    add rax, r11
    movsd xmm4, [rax+8]
    mulsd xmm4, [rax+8]
    mov rax, r15
    add rax, 3
    imul rax, 56
    add rax, r11
    movsd xmm5, [rax+16]
    mulsd xmm5, [rax+16]
    addsd xmm4, xmm5
    mov rax, r15
    add rax, 3
    imul rax, 56
    add rax, r11
    movsd xmm5, [rax+24]
    mulsd xmm5, [rax+24]
    addsd xmm4, xmm5
    mulsd xmm4, [rbp-1448]
    movsd xmm5, [C_0_5]
    mulsd xmm4, xmm5
    mov rax, r15
    add rax, 3
    imul rax, 56
    add rax, r11
    addsd xmm4, [rax+48]
    movsd [rbp-1480], xmm4

    # F += nu*(C_A-C_B)
    movsd xmm4, [rbp-1408]
    movsd xmm5, [rbp-1448]
    subsd xmm4, xmm5
    mulsd xmm4, [rbp-1400]
    addsd xmm4, [rbp-1024]
    movsd [rbp-1024], xmm4
    movsd xmm4, [rbp-1416]
    movsd xmm5, [rbp-1456]
    subsd xmm4, xmm5
    mulsd xmm4, [rbp-1400]
    addsd xmm4, [rbp-1048]
    movsd [rbp-1048], xmm4
    movsd xmm4, [rbp-1424]
    movsd xmm5, [rbp-1464]
    subsd xmm4, xmm5
    mulsd xmm4, [rbp-1400]
    addsd xmm4, [rbp-1032]
    movsd [rbp-1032], xmm4
    movsd xmm4, [rbp-1432]
    movsd xmm5, [rbp-1472]
    subsd xmm4, xmm5
    mulsd xmm4, [rbp-1400]
    addsd xmm4, [rbp-1040]
    movsd [rbp-1040], xmm4
    movsd xmm4, [rbp-1440]
    movsd xmm5, [rbp-1480]
    subsd xmm4, xmm5
    mulsd xmm4, [rbp-1400]
    addsd xmm4, [rbp-1056]
    movsd [rbp-1056], xmm4
.no_visc:
    # Store flux
    mov rax, r15
    imul rax, 40
    add rax, r13
    movsd [rax], [rbp-1024]
    movsd [rax+8], [rbp-1048]
    movsd [rax+16], [rbp-1032]
    movsd [rax+24], [rbp-1040]
    movsd [rax+32], [rbp-1056]

    inc r15
    mov rax, [rbp-8]
    cmp r15, rax
    jle .fluxloop

.done:
    add rsp, 4096
    pop r10
    pop r11
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
